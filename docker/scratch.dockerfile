FROM rust:1.95-alpine3.23 AS builder-base
# TEMPLATE: the system packages for the workspace's native deps — extend or
# trim (e.g. clang/llvm static builds for bindgen users, eudev-dev for
# libudev bindings; drop libpq without postgres).
RUN --mount=type=cache,target=/var/cache/apk \
    apk add \
        pkgconf build-base musl-dev openssl openssl-dev openssl-libs-static libpq libpq-dev protobuf protobuf-dev \
        perl
ENV OPENSSL_LIB_DIR=/usr/lib
ENV OPENSSL_INCLUDE_DIR=/usr/include/openssl
ENV PQ_LIB_DIR=/usr/lib
ENV PQ_INCLUDE_DIR=/usr/include/postgresql
ARG USER_ID=1000
ARG GROUP_ID=1000
ARG USER_NAME=builder
ARG GROUP_NAME=builder
RUN (test "${USER_ID}" != ""  || (echo "ARG USER_ID is empty"; exit 1)) \
    && (test "${GROUP_ID}" != ""  || (echo "ARG GROUP_ID is empty"; exit 1)) \
    && (test "${USER_NAME}" != ""  || (echo "ARG USER_NAME is empty"; exit 1)) \
    && (test "${GROUP_NAME}" != ""  || (echo "ARG GROUP_NAME is empty"; exit 1)) \
    && addgroup -g ${GROUP_ID} ${USER_NAME} \
    && adduser -u ${USER_ID} -D -s /bin/sh -G ${GROUP_NAME} ${USER_NAME} \
    && mkdir -p /build/artifacts \
    && chown -R ${USER_NAME}:${GROUP_NAME} /build
ENV CARGO_HOME=/home/${GROUP_NAME}/.cargo
USER ${USER_NAME}
RUN cargo install cargo-chef \
    && rm -rf ${CARGO_HOME}/registry ${CARGO_HOME}/git \
    && mkdir ${CARGO_HOME}/registry ${CARGO_HOME}/git
WORKDIR /build


FROM alpine:3.23 AS runtime-base
RUN --mount=type=cache,target=/var/cache/apk,sharing=private \
    apk add openssl ca-certificates
ARG USER_ID=1000
ARG GROUP_ID=1000
ARG USER_NAME=app
ARG GROUP_NAME=app
RUN (test "${USER_ID}" != ""  || (echo "ARG USER_ID is empty"; exit 1)) \
    && (test "${GROUP_ID}" != ""  || (echo "ARG GROUP_ID is empty"; exit 1)) \
    && (test "${USER_NAME}" != ""  || (echo "ARG USER_NAME is empty"; exit 1)) \
    && (test "${GROUP_NAME}" != ""  || (echo "ARG GROUP_NAME is empty"; exit 1)) \
    && addgroup -g ${GROUP_ID} ${USER_NAME} \
    && adduser -u ${USER_ID} -DH -s /bin/sh -G ${GROUP_NAME} ${USER_NAME} \
    && mkdir -p /app/workdir \
    && chown -R ${USER_NAME}:${GROUP_NAME} /app/workdir


FROM runtime-base AS pams
ARG USER_NAME=app
ARG GROUP_NAME=app
ENV PATH=/bin
RUN mkdir /pam \
    && grep -E "^root:x:" /etc/passwd > /pam/passwd \
    && grep -E "^root:x:" /etc/group > /pam/group \
    && grep -E "^root:" /etc/shadow > /pam/shadow \
    && grep -E "^${USER_NAME}:x:" /etc/passwd >> /pam/passwd \
    && grep -E "^${GROUP_NAME}:x:" /etc/group >> /pam/group \
    && grep -E "^${USER_NAME}:" /etc/shadow >> /pam/shadow


# Generate latest ca-certificates
FROM debian:trixie-slim AS certs
RUN apt update && apt install -y ca-certificates


FROM builder-base AS builder
ENV OPENSSL_STATIC=yes
ENV PQ_LIB_STATIC=yes
ENV PKG_CONFIG_ALL_STATIC=yes
ENV OPENSSL_LIBS="ssl:crypto"
ARG CARGO_ARGS=""
ARG CARGO_BUILD_DEBUG="false"
ARG EXECUTABLE_NAME
ARG ADDITIONAL_EXECUTABLES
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
    && if [ "${ADDITIONAL_EXECUTABLES}" != "" ]; then \
      for exe in ${ADDITIONAL_EXECUTABLES}; do \
        cargo build --bin ${exe} ${CARGO_RELEASE_FLAG} ${CARGO_ARGS} \
          && cp target/${CARGO_TARGET_FOLDER}/${exe} artifacts/bin/${exe}; \
      done; \
    fi \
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


FROM scratch
ARG USER_NAME=app
ARG GROUP_NAME=app
ARG EXECUTABLE_NAME
COPY --from=pams /pam/* /etc/
COPY --from=certs /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
COPY --from=runtime --chown=${USER_NAME}:${GROUP_NAME} /app /app
COPY --from=busybox:musl /bin/busybox /bin/busybox
RUN --mount=from=busybox:musl,source=/bin/busybox,dst=/bin/busybox [ "busybox", "ln", "-s", "/bin/busybox", "/bin/sh" ]
RUN --mount=from=busybox:musl,source=/bin/busybox,dst=/bin/busybox [ "busybox", "ln", "-s", "/bin/busybox", "/bin/[" ]
ENV PATH="/app/bin:${PATH}"
USER ${USER_NAME}
WORKDIR /app/workdir
ENTRYPOINT ["/app/docker-entrypoint.sh"]
#CMD ["--help"]
