FROM dart:stable

WORKDIR /app
COPY backend/server.dart backend/server.dart

ENV HOST=0.0.0.0
CMD ["dart", "run", "backend/server.dart"]
