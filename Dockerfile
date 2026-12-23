# syntax=docker/dockerfile:1
# The JAR includes both RocksDB JNI architectures; compile Java on the builder host.
FROM --platform=$BUILDPLATFORM maven:3.10.2-eclipse-temurin-27 AS builder
WORKDIR /build
COPY pom.xml .
COPY src ./src
RUN --mount=type=cache,id=bootfs-m2,target=/root/.m2/repository,sharing=locked \
    set -eu; \
    for attempt in 1 2 3; do \
        if mvn -B -ntp package -DskipTests \
            -Daether.connector.connectTimeout=30000 \
            -Daether.connector.requestTimeout=60000 \
            -Daether.connector.http.retryHandler.count=5; then \
            break; \
        fi; \
        if [ "$attempt" -eq 3 ]; then exit 1; fi; \
        echo "Maven package failed (attempt $attempt/3), retrying in 10s..." >&2; \
        sleep 10; \
    done

FROM eclipse-temurin:17-jre-jammy
ENV TZ=Asia/Shanghai \
    DEBIAN_FRONTEND=noninteractive
RUN set -eu; \
    for attempt in 1 2 3; do \
        if apt-get update \
            -o Acquire::Retries=5 \
            -o Acquire::http::Timeout=30 \
            -o Acquire::https::Timeout=30 \
            && apt-get install -y --no-install-recommends \
                -o Acquire::Retries=5 \
                -o Acquire::http::Timeout=30 \
                -o Acquire::https::Timeout=30 \
                ffmpeg; then \
            break; \
        fi; \
        rm -rf /var/lib/apt/lists/*; \
        if [ "$attempt" -eq 3 ]; then exit 1; fi; \
        echo "apt-get install failed (attempt $attempt/3), retrying in 10s..." >&2; \
        sleep 10; \
    done \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd -r bootfs && useradd -r -g bootfs bootfs \
    && mkdir -p /app /data/cache && chown -R bootfs:bootfs /app /data
WORKDIR /app
COPY --from=builder /build/target/bootfs-*.jar /app.jar
USER bootfs
EXPOSE 8181
ENTRYPOINT ["java", "-Dspring.profiles.active=prod", "-jar", "/app.jar"]
