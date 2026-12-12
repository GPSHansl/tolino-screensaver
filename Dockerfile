FROM python:3.12-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends android-tools-adb && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Optional: Playwright fuer Screenshot-Modus
ARG INSTALL_PLAYWRIGHT=false
RUN if [ "$INSTALL_PLAYWRIGHT" = "true" ]; then \
      pip install --no-cache-dir playwright && \
      playwright install chromium && \
      playwright install-deps chromium; \
    fi

COPY app/ app/
COPY templates/ templates/

VOLUME /data
ENV CONFIG_PATH=/data/config.yaml

CMD ["python", "-m", "app.main"]
