# syntax=docker/dockerfile:1
# Cliente web del gestor de proyectos (Spring Boot + Thymeleaf) - imagen multi-stage y multi-arquitectura (amd64 / arm64)

# ---------- Etapa 1: compilación ----------
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /build
COPY pom.xml .
RUN --mount=type=cache,target=/root/.m2 mvn -B -q dependency:go-offline
COPY src ./src
# Las pruebas y el análisis de calidad se ejecutan en el pipeline de CI antes de construir la imagen
RUN --mount=type=cache,target=/root/.m2 mvn -B -q package -DskipTests \
    && cp target/*.jar app.jar \
    && java -Djarmode=tools -jar app.jar extract --layers --launcher --destination extraido

# ---------- Etapa 2: ejecución ----------
FROM eclipse-temurin:21-jre-noble
LABEL org.opencontainers.image.source="https://github.com/Diegue83/microserviciofrontend" \
      org.opencontainers.image.description="Cliente web del gestor de proyectos (Spring Boot + Thymeleaf)"
RUN groupadd --system app && useradd --system --gid app --no-create-home app
WORKDIR /app
# Capas ordenadas de menos a más cambiantes para aprovechar la caché
COPY --from=build /build/extraido/dependencies/ ./
COPY --from=build /build/extraido/spring-boot-loader/ ./
COPY --from=build /build/extraido/snapshot-dependencies/ ./
COPY --from=build /build/extraido/application/ ./
USER app
EXPOSE 8080
ENV JAVA_OPTS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError"
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS http://localhost:8080/actuator/health/liveness || exit 1
ENTRYPOINT ["sh", "-c", "exec java $JAVA_OPTS org.springframework.boot.loader.launch.JarLauncher"]
