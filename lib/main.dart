import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

const apiBaseUrl = String.fromEnvironment(
  'NOVA_API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8765',
);
const brandColor = Color(0xFF6556D8);
const inkColor = Color(0xFF25223A);
const pageColor = Color(0xFFF8F7FC);
final ValueNotifier<ThemeMode> appThemeMode = ValueNotifier(ThemeMode.light);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  appThemeMode.value = prefs.getBool('dark_mode') == true
      ? ThemeMode.dark
      : ThemeMode.light;
  runApp(const NovaApp());
}

class NovaApp extends StatelessWidget {
  const NovaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(seedColor: brandColor);
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, mode, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Nova AI',
        themeMode: mode,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: colors.copyWith(
            primary: brandColor,
            surface: Colors.white,
          ),
          scaffoldBackgroundColor: pageColor,
          appBarTheme: const AppBarTheme(
            backgroundColor: pageColor,
            foregroundColor: inkColor,
            elevation: 0,
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: Color(0xFFEAE8F2)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: Color(0xFFEAE8F2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: brandColor, width: 1.5),
            ),
          ),
          snackBarTheme: SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: brandColor,
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xFF14131B),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF14131B),
            foregroundColor: Color(0xFFF4F1FF),
            elevation: 0,
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF24222D),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: Color(0xFF393644)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: Color(0xFF393644)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: brandColor, width: 1.5),
            ),
          ),
        ),
        home: const ChatsPage(),
      ),
    );
  }
}

Future<void> setDarkMode(bool enabled) async {
  appThemeMode.value = enabled ? ThemeMode.dark : ThemeMode.light;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('dark_mode', enabled);
}

class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key});

  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  final List<String> chats = <String>[];
  final TextEditingController searchController = TextEditingController();
  bool isLoading = true;
  bool searchOpen = false;

  List<String> get visibleChats {
    final query = searchController.text.trim().toLowerCase();
    if (query.isEmpty) return chats;
    return chats.where((name) => name.toLowerCase().contains(query)).toList();
  }

  @override
  void initState() {
    super.initState();
    loadChats();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> loadChats() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList('chat_names');
    final names = stored ?? <String>['Nova AI'];
    if (stored == null) await prefs.setStringList('chat_names', names);
    if (!mounted) return;
    setState(() {
      chats
        ..clear()
        ..addAll(names);
      isLoading = false;
    });
  }

  Future<void> saveChats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('chat_names', chats);
  }

  Future<void> openChat(String name) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ChatPage(name: name)));
  }

  Future<void> createChat() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Start a new chat'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
            hintText: 'Give this conversation a name',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Create chat'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null || name.isEmpty) return;
    if (chats.any((chat) => chat.toLowerCase() == name.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A chat with that name already exists.')),
      );
      return;
    }
    setState(() => chats.insert(0, name));
    await saveChats();
    if (mounted) await openChat(name);
  }

  Future<void> deleteChat(String name) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this chat?'),
        content: Text(
          '“$name” and its messages will be removed from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep chat'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldDelete != true) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('chat_$name');
    if (!mounted) return;
    setState(() => chats.remove(name));
    await saveChats();
  }

  Future<void> showAbout() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const NovaMark(size: 52),
        title: const Text('About Nova AI'),
        content: const Text(
          'Nova AI was created by Kush Tomar. Your chat history is saved on this device. When you chat with Nova AI, your messages are sent to Google Gemini to create a reply. Do not send passwords or other sensitive information.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shownChats = visibleChats;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 20,
        title: Row(
          children: [
            const NovaMark(size: 42),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nova AI',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  'Your everyday AI companion',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: Colors.blueGrey.shade600),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: searchOpen ? 'Close search' : 'Search chats',
            onPressed: () {
              setState(() {
                searchOpen = !searchOpen;
                searchController.clear();
              });
            },
            icon: Icon(searchOpen ? Icons.close : Icons.search),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (value) {
              if (value == 'about') showAbout();
              if (value == 'theme') {
                setDarkMode(appThemeMode.value != ThemeMode.dark);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'theme',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    appThemeMode.value == ThemeMode.dark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                  title: Text(
                    appThemeMode.value == ThemeMode.dark
                        ? 'Light mode'
                        : 'Dark mode',
                  ),
                ),
              ),
              const PopupMenuItem(
                value: 'about',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.info_outline),
                  title: Text('About and privacy'),
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
                  children: [
                    _buildWelcomeCard(context),
                    const SizedBox(height: 28),
                    if (searchOpen) ...[
                      TextField(
                        controller: searchController,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Search your chats',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 22),
                    ],
                    Text(
                      searchOpen ? 'Search results' : 'Your conversations',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (shownChats.isEmpty)
                      _buildEmptyState()
                    else
                      ...shownChats.map(
                        (name) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _buildChatTile(name),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 16,
                          color: Colors.blueGrey.shade500,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'Your chat history stays on this device',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: Colors.blueGrey.shade600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        'Nova AI made by Kush Tomar',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: Colors.blueGrey.shade500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isLoading ? null : createChat,
        icon: const Icon(Icons.add_comment_outlined),
        label: const Text('New chat'),
      ),
    );
  }

  Widget _buildWelcomeCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7567E8), Color(0xFF4A38B9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: brandColor.withValues(alpha: 0.20),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, size: 15, color: Colors.white),
                      SizedBox(width: 6),
                      Text(
                        'A little help, whenever you need it',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'What’s on your mind?',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ask a question, explore an idea, or just say hello.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.88),
                  height: 1.4,
                ),
              ),
            ],
          );
          final action = FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF4A38B9),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            ),
            onPressed: () => openChat('Nova AI'),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Chat with Nova'),
          );
          return compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [copy, const SizedBox(height: 20), action],
                )
              : Row(
                  children: [
                    Expanded(child: copy),
                    const SizedBox(width: 20),
                    action,
                  ],
                );
        },
      ),
    );
  }

  Widget _buildChatTile(String name) {
    return FutureBuilder<SharedPreferences>(
      future: SharedPreferences.getInstance(),
      builder: (context, snapshot) {
        final saved = snapshot.data?.getStringList('chat_$name');
        final preview = saved == null || saved.isEmpty
            ? 'Start a fresh conversation'
            : saved.last.replaceFirst('🤖 ', '');
        final isAI = name.toLowerCase() == 'nova ai';
        return Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 9,
            ),
            leading: CircleAvatar(
              radius: 25,
              backgroundColor: isAI
                  ? const Color(0xFFE9E5FF)
                  : const Color(0xFFF0EFF7),
              child: isAI
                  ? const Icon(Icons.auto_awesome, color: brandColor)
                  : Text(
                      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
                      style: const TextStyle(
                        color: brandColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            title: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                preview,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.blueGrey.shade600),
              ),
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Chat options',
              onSelected: (value) {
                if (value == 'delete') deleteChat(name);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_outline),
                    title: Text('Delete chat'),
                  ),
                ),
              ],
              icon: const Icon(Icons.more_horiz),
            ),
            onTap: () => openChat(name),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Icon(
            Icons.forum_outlined,
            size: 42,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No chats found',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Try another name or start a new chat.',
            style: TextStyle(color: Colors.blueGrey.shade600),
          ),
        ],
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.name});

  final String name;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController input = TextEditingController();
  final ScrollController scrollController = ScrollController();
  final stt.SpeechToText speech = stt.SpeechToText();
  late final List<String> messages;
  bool isLoading = true;
  bool isReplying = false;
  bool isListening = false;

  String get storageKey {
    final name = widget.name;
    return 'chat_$name';
  }

  @override
  void initState() {
    super.initState();
    messages = <String>[];
    loadMessages();
  }

  @override
  void dispose() {
    speech.stop();
    input.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Future<void> toggleVoiceInput() async {
    if (speech.isListening) {
      await speech.stop();
      if (mounted) setState(() => isListening = false);
      return;
    }
    final available = await speech.initialize(
      onStatus: (status) {
        if (mounted) setState(() => isListening = status == 'listening');
      },
      onError: (_) {
        if (mounted) {
          setState(() => isListening = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Voice input is not available in this browser.'),
            ),
          );
        }
      },
    );
    if (!available) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Allow microphone access to use voice input.'),
          ),
        );
      }
      return;
    }
    if (mounted) setState(() => isListening = true);
    await speech.listen(
      onResult: (result) {
        input.value = TextEditingValue(
          text: result.recognizedWords,
          selection: TextSelection.collapsed(
            offset: result.recognizedWords.length,
          ),
        );
      },
    );
  }

  Future<void> loadMessages() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(storageKey);
    if (!mounted) return;
    setState(() {
      messages
        ..clear()
        ..addAll(stored ?? const <String>[]);
      isLoading = false;
    });
    _scrollToBottom();
  }

  Future<void> saveMessages() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(storageKey, messages);
  }

  Future<bool> confirmAIPrivacy() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('gemini_messages_consent') == true) return true;
    if (!mounted) return false;
    final allowed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const NovaMark(size: 48),
        title: const Text('A quick privacy note'),
        content: const Text(
          'Your messages are sent to Google Gemini so it can reply. Google may use data from its free AI service to improve products. Your chat history is stored on this device. Please do not send passwords or sensitive personal information.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (allowed == true) {
      await prefs.setBool('gemini_messages_consent', true);
    }
    return allowed == true;
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || isLoading || isReplying) return;
    if (!await confirmAIPrivacy()) return;
    setState(() {
      messages.add(text);
      input.clear();
    });
    await saveMessages();
    _scrollToBottom();
    if (!mounted) return;
    setState(() => isReplying = true);
    try {
      final history = messages.map((message) {
        final isAI = message.startsWith('🤖 ');
        return <String, String>{
          'role': isAI ? 'model' : 'user',
          'text': isAI ? message.substring(2).trimLeft() : message,
        };
      }).toList();
      final response = await http
          .post(
            Uri.parse('$apiBaseUrl/chat'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'messages': history}),
          )
          .timeout(const Duration(seconds: 90));
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        final error = result['error']?.toString();
        throw Exception(error ?? 'Nova AI could not reply right now.');
      }
      final reply = result['reply'] as String?;
      if (reply == null || reply.trim().isEmpty) {
        throw Exception('Nova AI returned an empty reply.');
      }
      if (!mounted) return;
      final cleanReply = reply.trim();
      setState(() => messages.add('🤖 $cleanReply'));
      await saveMessages();
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      final message = error is http.ClientException
          ? 'Could not reach Nova AI. Check your connection and try again.'
          : error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => isReplying = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scrollController.hasClients) return;
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> clearChat() async {
    final shouldClear = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear this conversation?'),
        content: const Text(
          'This removes the saved messages from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear chat'),
          ),
        ],
      ),
    );
    if (shouldClear != true) return;
    setState(messages.clear);
    await saveMessages();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: Row(
          children: [
            const NovaMark(size: 38),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.name,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'AI assistant',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.blueGrey.shade600,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Chat options',
            onSelected: (value) {
              if (value == 'clear') clearChat();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'clear',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_sweep_outlined),
                  title: Text('Clear conversation'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              Expanded(
                child: isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : messages.isEmpty && !isReplying
                    ? _buildChatWelcome(context)
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                        itemCount: messages.length + (isReplying ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == messages.length) {
                            return const _TypingBubble();
                          }
                          return _MessageBubble(message: messages[index]);
                        },
                      ),
              ),
              _buildComposer(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChatWelcome(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NovaMark(size: 72),
            const SizedBox(height: 18),
            Text(
              'Hello, I’m Nova.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'What would you like to talk about?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: Colors.blueGrey.shade600),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _SuggestionChip(
                  label: 'Help me learn',
                  icon: Icons.lightbulb_outline,
                  onTap: () => input.text = 'Help me learn something new.',
                ),
                _SuggestionChip(
                  label: 'Write something',
                  icon: Icons.edit_outlined,
                  onTap: () => input.text = 'Help me write a message.',
                ),
                _SuggestionChip(
                  label: 'Plan my day',
                  icon: Icons.today_outlined,
                  onTap: () => input.text = 'Help me plan my day.',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: input,
                enabled: !isLoading && !isReplying,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => send(),
                decoration: const InputDecoration(
                  hintText: 'Message Nova AI…',
                  prefixIcon: Icon(Icons.chat_bubble_outline),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: isListening ? 'Stop voice input' : 'Speak a message',
              onPressed: isLoading || isReplying ? null : toggleVoiceInput,
              color: isListening ? Colors.red : brandColor,
              icon: Icon(isListening ? Icons.mic : Icons.mic_none),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: 'Send message',
              onPressed: isLoading || isReplying ? null : send,
              style: IconButton.styleFrom(
                backgroundColor: brandColor,
                foregroundColor: Colors.white,
                minimumSize: const Size(54, 54),
              ),
              icon: isReplying
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.arrow_upward_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class NovaMark extends StatelessWidget {
  const NovaMark({super.key, this.size = 42});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF8578F0), Color(0xFF5746C8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.34),
        boxShadow: [
          BoxShadow(
            color: brandColor.withValues(alpha: 0.20),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(
        Icons.auto_awesome_rounded,
        color: Colors.white,
        size: size * 0.52,
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final isAI = message.startsWith('🤖 ');
    final displayText = isAI ? message.substring(2).trimLeft() : message;
    return Align(
      alignment: isAI ? Alignment.centerLeft : Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.80,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (isAI) ...[const NovaMark(size: 30), const SizedBox(width: 8)],
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: isAI
                        ? Theme.of(context).colorScheme.surface
                        : brandColor,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(isAI ? 5 : 20),
                      bottomRight: Radius.circular(isAI ? 20 : 5),
                    ),
                    border: isAI
                        ? Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          )
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.035),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: SelectableText(
                    displayText,
                    style: TextStyle(
                      color: isAI
                          ? Theme.of(context).colorScheme.onSurface
                          : Colors.white,
                      height: 1.42,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NovaMark(size: 30),
            SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.all(Radius.circular(18)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Text('Nova is thinking…'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 17, color: brandColor),
      label: Text(label),
      onPressed: onTap,
      backgroundColor: Theme.of(context).colorScheme.surface,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
  }
}
