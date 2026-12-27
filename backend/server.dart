import 'dart:convert';
import 'dart:io';

const defaultOrigins = 'http://localhost:63343,http://127.0.0.1:63343';
const requestsPerMinute = 20;
final Map<String, List<DateTime>> requestTimes = <String, List<DateTime>>{};

Future<void> main() async {
  final apiKey = await readApiKey();
  if (apiKey.isEmpty) {
    stderr.writeln('GEMINI_API_KEY is missing from the environment and .env.');
    exitCode = 1;
    return;
  }

  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8765;
  final host = Platform.environment['HOST']?.trim() ?? '127.0.0.1';
  final address =
      InternetAddress.tryParse(host) ?? InternetAddress.loopbackIPv4;
  final server = await HttpServer.bind(address, port);
  stdout.writeln('Nova AI server is ready on $host:$port');

  await for (final request in server) {
    await handleRequest(request, apiKey);
  }
}

Future<String> readApiKey() async {
  final fromEnvironment = Platform.environment['GEMINI_API_KEY']?.trim();
  if (fromEnvironment != null && fromEnvironment.isNotEmpty) {
    return fromEnvironment;
  }
  final envFile = File('.env');
  if (!await envFile.exists()) return '';
  final lines = await envFile.readAsLines();
  for (final line in lines) {
    final cleanLine = line.trim().replaceFirst('\uFEFF', '');
    if (cleanLine.startsWith('GEMINI_API_KEY=')) {
      return cleanLine.substring('GEMINI_API_KEY='.length).trim();
    }
  }
  return '';
}

Set<String> allowedOrigins() {
  final configured = Platform.environment['NOVA_ALLOWED_ORIGINS']?.trim() ?? '';
  final source = configured.isEmpty ? defaultOrigins : configured;
  return source
      .split(',')
      .map((origin) => origin.trim())
      .where((origin) => origin.isNotEmpty)
      .toSet();
}

Future<void> handleRequest(HttpRequest request, String apiKey) async {
  final response = request.response;
  final origin = request.headers.value('origin');
  final origins = allowedOrigins();
  if (origin != null && !origins.contains(origin)) {
    await sendJson(response, HttpStatus.forbidden, {
      'error': 'This app address is not allowed to use the Nova AI service.',
    });
    return;
  }
  if (origin != null) {
    response.headers.set('Access-Control-Allow-Origin', origin);
    response.headers.set('Access-Control-Allow-Methods', 'POST, OPTIONS, GET');
    response.headers.set('Access-Control-Allow-Headers', 'Content-Type');
    response.headers.set('Vary', 'Origin');
  }

  if (request.method == 'GET' && request.uri.path == '/health') {
    await sendJson(response, HttpStatus.ok, {'status': 'ok'});
    return;
  }
  if (request.method == 'OPTIONS' && request.uri.path == '/chat') {
    response.statusCode = HttpStatus.noContent;
    await response.close();
    return;
  }
  if (request.method != 'POST' || request.uri.path != '/chat') {
    await sendJson(response, HttpStatus.notFound, {'error': 'Not found'});
    return;
  }

  final now = DateTime.now().toUtc();
  final clientAddress =
      request.connectionInfo?.remoteAddress.address ?? 'unknown';
  final recentRequests = requestTimes.putIfAbsent(
    clientAddress,
    () => <DateTime>[],
  )..removeWhere((time) => now.difference(time) >= const Duration(minutes: 1));
  if (recentRequests.length >= requestsPerMinute) {
    response.headers.set('Retry-After', '60');
    await sendJson(response, HttpStatus.tooManyRequests, {
      'error': 'Please wait a minute before sending more messages.',
    });
    return;
  }
  recentRequests.add(now);

  try {
    final rawBody = await utf8.decoder.bind(request).join();
    if (rawBody.length > 20000) {
      await sendJson(response, HttpStatus.requestEntityTooLarge, {
        'error': 'Message is too large.',
      });
      return;
    }

    final payload = jsonDecode(rawBody) as Map<String, dynamic>;
    final rawMessages = payload['messages'];
    final messages = rawMessages is List ? rawMessages : <dynamic>[];
    final contents = messages
        .whereType<Map>()
        .where(
          (item) =>
              (item['role'] == 'user' || item['role'] == 'model') &&
              item['text'] is String,
        )
        .toList()
        .reversed
        .take(20)
        .toList()
        .reversed
        .map(
          (item) => {
            'role': item['role'],
            'parts': [
              {'text': item['text']},
            ],
          },
        )
        .toList();

    if (contents.isEmpty || contents.last['role'] != 'user') {
      await sendJson(response, HttpStatus.badRequest, {
        'error': 'A user message is required.',
      });
      return;
    }

    final client = HttpClient();
    try {
      final upstream = await client.postUrl(
        Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent',
        ),
      );
      upstream.headers.contentType = ContentType.json;
      upstream.headers.set('x-goog-api-key', apiKey);
      upstream.write(
        jsonEncode({
          'contents': contents,
          'generationConfig': {'maxOutputTokens': 400},
        }),
      );

      final googleResponse = await upstream.close();
      final rawResult = await utf8.decoder.bind(googleResponse).join();
      final result = jsonDecode(rawResult) as Map<String, dynamic>;
      final statusCode = googleResponse.statusCode;
      if (statusCode < 200 || statusCode >= 300) {
        stderr.writeln('Gemini request failed with HTTP $statusCode.');
        await sendJson(response, HttpStatus.badGateway, {
          'error': 'Gemini could not answer. Check API access or try later.',
        });
        return;
      }

      final candidates = result['candidates'];
      final candidate = candidates is List && candidates.isNotEmpty
          ? candidates.first as Map<String, dynamic>
          : null;
      final content = candidate?['content'];
      final parts = content is Map ? content['parts'] : null;
      final reply = parts is List
          ? parts
                .whereType<Map>()
                .map(
                  (part) =>
                      part['text'] is String ? part['text'] as String : '',
                )
                .join()
                .trim()
          : '';
      if (reply.isEmpty) {
        await sendJson(response, HttpStatus.badGateway, {
          'error': 'Gemini returned an empty reply.',
        });
        return;
      }
      await sendJson(response, HttpStatus.ok, {'reply': reply});
    } finally {
      client.close(force: true);
    }
  } catch (error) {
    stderr.writeln('Local AI request failed: $error');
    await sendJson(response, HttpStatus.badRequest, {
      'error': 'Could not process the message.',
    });
  }
}

Future<void> sendJson(
  HttpResponse response,
  int status,
  Map<String, Object?> body,
) async {
  response.statusCode = status;
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(body));
  await response.close();
}
