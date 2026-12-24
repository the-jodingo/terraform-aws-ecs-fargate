FROM python:3.13-slim

WORKDIR /srv

# CPU-only PyTorch: Fargate has no GPU, and the default build adds gigabytes of CUDA.
COPY requirements.txt .
RUN pip install --no-cache-dir --extra-index-url https://download.pytorch.org/whl/cpu \
      "torch==$(sed -n 's/^torch==//p' requirements.txt)+cpu" -r requirements.txt

# Bake the reranker into the image so a task never downloads it at startup.
ENV HF_HOME=/opt/hf
RUN python -c "from sentence_transformers import CrossEncoder; CrossEncoder('cross-encoder/ms-marco-MiniLM-L-6-v2')"
ENV HF_HUB_OFFLINE=1 PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1

COPY *.py ./
COPY docs ./docs

USER 10001
EXPOSE 8000
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
