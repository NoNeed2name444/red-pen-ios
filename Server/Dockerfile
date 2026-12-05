FROM node:24-alpine
WORKDIR /app
COPY server.mjs generation.mjs generation-jobs.mjs opus.mjs paid-gemini.mjs providers.mjs free-providers.mjs study.mjs account.mjs release-pages.mjs voice.mjs clinical-study.mjs question-coaching.mjs package.json ./
COPY verification/ ./verification/
ENV STUDY_JOB_DIRECTORY=/var/lib/stethoscore/generation-jobs
RUN chmod -R a+rX /app \
    && mkdir -p "$STUDY_JOB_DIRECTORY" \
    && chown -R node:node /var/lib/stethoscore
VOLUME ["/var/lib/stethoscore"]
USER node
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/health >/dev/null || exit 1
CMD ["node", "server.mjs"]
