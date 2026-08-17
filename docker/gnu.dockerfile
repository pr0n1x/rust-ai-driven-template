FROM rust:1.95-slim-trixie AS builder-base
RUN apt-get update && apt-get upgrade -y
# TEMPLATE: the system packages for the workspace's native deps — extend or
# trim (e.g. libudev-dev for libudev bindings; drop libpq-dev without
# postgres).
RUN apt-get install -y pkg-config openssl clang libclang-dev libpq-dev protobuf-compiler perl make
ARG USER_ID=1000
ARG GROUP_ID=1000
ARG USER_NAME=builder
ARG GROUP_NAME=builder
RUN (test "${USER_ID}" != ""  || (echo "ARG USER_ID is empty"; exit 1)) \
    && (test "${GROUP_ID}" != ""  || (echo "ARG GROUP_ID is empty"; exit 1)) \
    && (test "${USER_NAME}" != ""  || (echo "ARG USER_NAME is empty"; exit 1)) \
    && (test "${GROUP_NAME}" != ""  || (echo "ARG GROUP_NAME is empty"; exit 1)) \
    && NON_UNIQ_FLAG="" \
    && test "${GROUP_ID}" = "1000" && NON_UNIQ_FLAG="-o" || true \
    && groupadd -g ${GROUP_ID} $NON_UNIQ_FLAG ${GROUP_NAME} \
    && useradd -m $NON_UNIQ_FLAG -u ${USER_ID} -g ${GROUP_NAME} ${USER_NAME} \
    && mkdir -p /build/artifacts \
    && chown -R ${USER_NAME}:${GROUP_NAME} /build
ENV CARGO_HOME=/home/${GROUP_NAME}/.cargo
USER ${USER_NAME}
RUN cargo install cargo-chef \
    && rm -rf ${CARGO_HOME}/registry ${CARGO_HOME}/git \
    && mkdir ${CARGO_HOME}/registry ${CARGO_HOME}/git
WORKDIR /build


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


FROM builder-base AS builder
ARG CARGO_ARGS=""
ARG CARGO_BUILD_DEBUG="false"
ARG EXECUTABLE_NAME
ARG ADDITIONAL_EXECUTABLES=""
# "true" runs `<binary> bundle-assets` after the build and ships the result
# as /app/assets — for binaries whose embedded asset references point into
# the build tree. Other builds ship an empty dir.
ARG BUNDLE_ASSETS="false"
# TEMPLATE: COPY every workspace source directory the build needs.
COPY --chown=${USER_ID}:${GROUP_ID} Cargo.* .
COPY --chown=${USER_ID}:${GROUP_ID} crates crates
RUN --mount=type=cache,uid=${USER_ID},gid=${GROUP_ID},sharing=private,target=/home/${USER_NAME}/.cargo/git \
    --mount=type=cache,uid=${USER_ID},gid=${GROUP_ID},sharing=private,target=/home/${USER_NAME}/.cargo/registry \
    --mount=type=cache,uid=${USER_ID},gid=${GROUP_ID},sharing=private,target=/build/target \
    CARGO_RELEASE_FLAG="--release" && CARGO_TARGET_FOLDER="release" \
    && if [ "${CARGO_BUILD_DEBUG}" = "true" ]; then CARGO_RELEASE_FLAG=""; CARGO_TARGET_FOLDER="debug"; fi \
    && if [ "${EXECUTABLE_NAME}" = "" ]; then echo "ARG EXECUTABLE_NAME is empty"; exit 1; fi \
    && cargo build --bin ${EXECUTABLE_NAME} ${CARGO_RELEASE_FLAG} ${CARGO_ARGS} \
    && mkdir -p artifacts/bin artifacts/assets \
    && cp target/${CARGO_TARGET_FOLDER}/${EXECUTABLE_NAME} artifacts/${EXECUTABLE_NAME} \
    && for exe in ${ADDITIONAL_EXECUTABLES}; do \
      cargo build --bin ${exe} ${CARGO_RELEASE_FLAG} ${CARGO_ARGS} \
        && cp target/${CARGO_TARGET_FOLDER}/${exe} artifacts/bin/${exe}; \
    done \
    && if [ "${BUNDLE_ASSETS}" = "true" ]; then \
      ./artifacts/${EXECUTABLE_NAME} bundle-assets artifacts/assets; \
    fi


FROM runtime-base AS runtime
ARG EXECUTABLE_NAME
RUN if [ "${EXECUTABLE_NAME}" = "" ]; then echo "ARG EXECUTABLE_NAME is empty"; exit 1; fi
COPY --from=builder --chown=root:root /build/artifacts/${EXECUTABLE_NAME} /app/${EXECUTABLE_NAME}
COPY --from=builder --chown=root:root /build/artifacts/bin /app/bin
COPY --from=builder --chown=root:root /build/artifacts/assets /app/assets
ENV EXECUTABLE_NAME=${EXECUTABLE_NAME}
COPY --chmod=755 docker/docker-entrypoint.sh /app/docker-entrypoint.sh
RUN sed "s/\${EXECUTABLE_NAME}/${EXECUTABLE_NAME}/g" -i /app/docker-entrypoint.sh \
    && chown root:root /app /app/${EXECUTABLE_NAME} \
    && chmod 755 /app/${EXECUTABLE_NAME} \
    && (cd /app/bin && ln -s /app/${EXECUTABLE_NAME} .)
ENV PATH="/app/bin:${PATH}"
USER ${USER_NAME}
WORKDIR /app/workdir
ENTRYPOINT ["/app/docker-entrypoint.sh"]
