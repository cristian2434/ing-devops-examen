# Etapa de dependencias (cache de Maven)
FROM eclipse-temurin:24-jdk AS dependencies
WORKDIR /app
COPY pom.xml mvnw ./
COPY .mvn .mvn
RUN chmod +x mvnw && ./mvnw dependency:go-offline -B

# Etapa de pruebas: ejecuta las pruebas unitarias + cobertura DENTRO del contenedor.
# No forma parte de la imagen final; el pipeline la invoca con --target test.
FROM eclipse-temurin:24-jdk AS test
WORKDIR /app
COPY --from=dependencies /root/.m2 /root/.m2
COPY . .
RUN chmod +x mvnw && ./mvnw -B clean verify

# Etapa de compilacion
FROM eclipse-temurin:24-jdk AS compile
WORKDIR /app
COPY --from=dependencies /root/.m2 /root/.m2
COPY . .
RUN chmod +x mvnw && ./mvnw clean package -DskipTests -B

# Etapa de produccion (solo JRE)
FROM eclipse-temurin:24-jre AS prod
WORKDIR /app
# curl se usa en el healthcheck del docker-compose
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*
COPY --from=compile /app/target/bdget-0.0.1-SNAPSHOT.jar /app/bdget.jar
ENV TNS_ADMIN=/app/wallet
RUN useradd -r -u 1001 appuser
USER appuser
EXPOSE 8081
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD curl -fsS http://localhost:8081/api/health || exit 1
ENTRYPOINT ["java", "-jar", "/app/bdget.jar"]