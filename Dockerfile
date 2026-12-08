# Multi-stage Dockerfile for jeetSocial
# Stage 1: Build dependencies
FROM python:3.13-alpine AS builder
WORKDIR /app
# Install build deps
RUN apk add --no-cache build-base postgresql-client postgresql-dev curl
COPY requirements-runtime.txt .
COPY requirements-dev.txt .
# Install runtime deps into /install
RUN pip install --target /install -r requirements-runtime.txt
# Install dev deps for testing
RUN pip install --target /install -r requirements-dev.txt

# Stage 2: Final image
FROM python:3.13-alpine
# Install runtime deps
RUN apk upgrade --no-cache && apk add --no-cache postgresql-client postgresql-dev
WORKDIR /app
# Copy runtime packages from builder stage
COPY --from=builder /install /usr/local/lib/python3.13/site-packages
# Copy bin scripts from builder stage
COPY --from=builder /install/bin /usr/local/bin
# Set PATH
ENV PATH=/usr/local/bin:$PATH
# Ensure WebSocket dependencies are available (install directly in final stage)
RUN pip install flask-socketio==5.3.6 python-socketio==5.16.2 gevent==25.9.1 gevent-websocket==0.10.1 eventlet==0.40.3 dnspython==2.9.2 --no-cache-dir
# Keep packaging tools patched (base image ships older setuptools/wheel)
RUN pip install --no-cache-dir --upgrade setuptools==84.1.0 "wheel>=0.46.2"
# Copy application files
COPY app app
COPY migrations migrations
COPY wait-for-it.sh wait-for-it.sh
COPY wait-for-db-healthy.sh wait-for-db-healthy.sh
COPY init_db.py init_db.py
COPY run_migrations.py run_migrations.py
COPY tests tests
# Include pre-generated reports (Trivy JSON) so tests can read them inside the container
COPY reports reports
COPY app/static static
COPY run.py run.py
COPY run_socketio.py run_socketio.py
# Make scripts executable
RUN chmod +x wait-for-it.sh wait-for-db-healthy.sh
# Create instance dir
RUN mkdir -p /app/instance
# Drop pip from the runtime image: the base image's pip vendors packages with known advisories
RUN python -m pip uninstall -y pip
# Run as an unprivileged user
RUN adduser -D -u 1000 app && chown -R app:app /app
USER app

EXPOSE 5678
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD python -c "import socket; socket.create_connection(('127.0.0.1', 5678), 3)" || exit 1
CMD ["python", "run.py"]