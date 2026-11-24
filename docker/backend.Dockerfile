# syntax=docker/dockerfile:1
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /build

COPY pom.xml ./
COPY src ./src
RUN --mount=type=cache,target=/root/.m2/repository mvn -B -ntp -DskipTests package

FROM eclipse-temurin:21-jre-alpine AS runtime
ENV CURRICULOS_DIR=/var/lib/auto-candidate/curriculos \
    CURRICULOS_FONTE=/usr/share/fonts/dejavu/DejaVuSans.ttf
RUN apk add --no-cache font-dejavu \
    && addgroup -S app && adduser -S -G app app \
    && test -r "$CURRICULOS_FONTE" \
    && mkdir -p "$CURRICULOS_DIR" \
    && chown app:app "$CURRICULOS_DIR"
WORKDIR /app
COPY --from=build /build/target/auto-candidate-backend.jar /app/app.jar

USER app
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
