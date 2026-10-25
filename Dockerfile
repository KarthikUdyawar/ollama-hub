ARG OLLAMA_VERSION=latest
FROM ollama/ollama:${OLLAMA_VERSION}

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 11434
ENTRYPOINT ["/entrypoint.sh"]
