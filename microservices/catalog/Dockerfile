FROM python:3.12-slim AS base
WORKDIR /app
COPY app.py .

FROM base AS test
COPY test_app.py .
RUN python -m unittest -v test_app

FROM base AS runtime
EXPOSE 8080
CMD ["python", "app.py"]
