#!/bin/bash
# Start Ollama, pull any model in /models.txt that is missing, then keep serving.
# models.txt line format:  <model>  [gpu]
# "gpu" also creates <model>-gpu with num_gpu 99 (force full GPU offload).
set -uo pipefail

MODELS_FILE="${MODELS_FILE:-/models.txt}"

ollama serve &
SERVER_PID=$!

trap 'kill -TERM "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID"; exit 0' TERM INT

echo "[entrypoint] waiting for ollama server..."
until ollama list >/dev/null 2>&1; do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    echo "[entrypoint] ollama server exited during startup" >&2
    exit 1
  fi
  sleep 1
done

if [ -f "$MODELS_FILE" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    read -r model flag <<< "$line"
    [ -z "${model:-}" ] && continue

    if ollama show "$model" >/dev/null 2>&1; then
      echo "[entrypoint] already present: $model"
    else
      echo "[entrypoint] pulling: $model"
      ollama pull "$model" || echo "[entrypoint] WARN: failed to pull $model" >&2
    fi

    if [ "${flag:-}" = "gpu" ]; then
      variant="${model}-gpu"
      if ollama show "$variant" >/dev/null 2>&1; then
        echo "[entrypoint] already present: $variant"
      elif ollama show "$model" >/dev/null 2>&1; then
        echo "[entrypoint] creating: $variant"
        printf 'FROM %s\nPARAMETER num_gpu 99\n' "$model" > /tmp/Modelfile
        ollama create "$variant" -f /tmp/Modelfile \
          || echo "[entrypoint] WARN: failed to create $variant" >&2
      fi
    fi
  done < "$MODELS_FILE"
else
  echo "[entrypoint] no $MODELS_FILE, skipping model pulls"
fi

echo "[entrypoint] ready"
wait "$SERVER_PID"
