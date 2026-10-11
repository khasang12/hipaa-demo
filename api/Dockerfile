FROM python:3.12-slim
WORKDIR /app
RUN pip install --no-cache-dir \
    fastapi==0.115.6 uvicorn==0.32.1 "psycopg[binary]==3.2.3" \
    PyJWT==2.10.1 cryptography==44.0.0 Faker==33.1.0
COPY app app
COPY tests tests
ENV PYTHONPATH=/app PYTHONUNBUFFERED=1
