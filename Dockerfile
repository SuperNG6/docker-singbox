FROM --platform=$BUILDPLATFORM mirror.gcr.io/library/golang:1.27 AS builder

ARG VERSION
WORKDIR /src

RUN git clone --depth 1 --branch "${VERSION}" https://github.com/SagerNet/sing-box.git .

ARG TARGETARCH
ARG TARGETVARIANT
ENV CGO_ENABLED=0 \
    GOOS=linux \
    GOARCH=$TARGETARCH

RUN set -eu; \
    case "${TARGETARCH}/${TARGETVARIANT:-}" in \
        amd64/v2|amd64/v3) export GOAMD64="$TARGETVARIANT" ;; \
        arm/v7) export GOARM=7 ;; \
    esac; \
    TAGS="$(cat release/DEFAULT_BUILD_TAGS_OTHERS)"; \
    LDFLAGS_SHARED="$(cat release/LDFLAGS)"; \
    : "${TAGS:?empty release/DEFAULT_BUILD_TAGS_OTHERS}" "${LDFLAGS_SHARED:?empty release/LDFLAGS}"; \
    go build -v -trimpath \
        -tags "$TAGS" \
        -ldflags "-X github.com/sagernet/sing-box/constant.Version=${VERSION#v} $LDFLAGS_SHARED -s -w -buildid=" \
        -o /src/sing-box \
        ./cmd/sing-box

FROM gcr.io/distroless/static-debian12:latest

COPY --from=builder --chown=0:0 --chmod=755 /src/sing-box /usr/bin/sing-box

VOLUME /etc/sing-box
ENV TZ=Asia/Shanghai

ENTRYPOINT ["/usr/bin/sing-box"]
CMD ["run", "-D", "/etc/sing-box"]
