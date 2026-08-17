FROM debian:trixie-slim AS runtime-base
RUN --mount=type=cache,target=/var/lib/apt/lists/,sharing=private \
    apt-get update && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends \
    openssl libpq-dev ca-certificates
ARG USER_ID=1000
ARG GROUP_ID=1000
ARG USER_NAME=app
ARG GROUP_NAME=app
RUN (test "${USER_ID}" != ""  || (echo "ARG USER_ID is empty"; exit 1)) \
    && (test "${GROUP_ID}" != ""  || (echo "ARG GROUP_ID is empty"; exit 1)) \
    && (test "${USER_NAME}" != ""  || (echo "ARG USER_NAME is empty"; exit 1)) \
    && (test "${GROUP_NAME}" != ""  || (echo "ARG GROUP_NAME is empty"; exit 1)) \
    && NON_UNIQ_FLAG="" \
    && test "${GROUP_ID}" = "1000" && NON_UNIQ_FLAG="-o" || true \
    && groupadd -g ${GROUP_ID} $NON_UNIQ_FLAG ${GROUP_NAME} \
    && useradd -m $NON_UNIQ_FLAG -u ${USER_ID} -g ${GROUP_NAME} ${USER_NAME} \
    && mkdir -p /app/workdir \
    && chown -R ${USER_NAME}:${GROUP_NAME} /app/workdir

FROM runtime-base AS runtime
ARG EXECUTABLE_NAME
RUN if [ "${EXECUTABLE_NAME}" = "" ]; then echo "ARG EXECUTABLE_NAME is empty"; exit 1; fi
ENV EXECUTABLE_NAME=${EXECUTABLE_NAME}
COPY --chmod=755 docker/docker-entrypoint.sh /app/docker-entrypoint.sh
RUN sed "s/\${EXECUTABLE_NAME}/${EXECUTABLE_NAME}/g" -i /app/docker-entrypoint.sh \
    && mkdir /app/bin \
    && (cd /app/bin && ln -s /app/${EXECUTABLE_NAME} .)
ENV PATH="/app/bin:${PATH}"
ARG USER_NAME=app
USER ${USER_NAME}
WORKDIR /app/workdir
ENTRYPOINT ["/app/docker-entrypoint.sh"]
