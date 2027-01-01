FROM python:3.12-slim-bookworm AS model
# Model diunduh dari halaman rilis repo ini dan dicocokkan sidik jarinya.
ARG MODEL_URL=https://github.com/ikhsann2/waste-intelligence/releases/download/model-ai
WORKDIR /model
COPY classification/model/ ./
ADD ${MODEL_URL}/clip-vit-b32-vision-int8.onnx ${MODEL_URL}/yolox_tiny.onnx ./
RUN python -c "import hashlib,json; s=json.load(open('laporan.json'))['sha256']; [(_ for _ in ()).throw(SystemExit('Sidik jari model berbeda: '+f)) for f,h in s.items() if hashlib.sha256(open(f,'rb').read()).hexdigest()!=h]; print('Model cocok')" && chmod 644 ./*

FROM python:3.12-slim-bookworm
WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 MALLOC_ARENA_MAX=2 OMP_NUM_THREADS=1 MODEL_DIR=/app/classification/model
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt && useradd -m -u 1001 ai
COPY main.py ./
COPY classification/ classification/
COPY prediction/ prediction/
COPY route_optimization/ route_optimization/
COPY volume_estimation/ volume_estimation/
COPY --from=model /model/ classification/model/
USER ai
EXPOSE 8000
CMD ["sh", "-c", "exec uvicorn main:app --host 0.0.0.0 --port ${PORT:-8000} --workers 1 --no-server-header"]
