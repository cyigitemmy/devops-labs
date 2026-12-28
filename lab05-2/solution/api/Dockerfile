# Stage 1: build the program with Maven and a full JDK
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /src
COPY pom.xml .
RUN mvn -q -B dependency:go-offline
COPY src ./src
RUN mvn -q -B package

# Stage 2: keep only the Java runtime and the finished program
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
COPY --from=build /src/target/fees-api.jar .
USER 10001:10001
EXPOSE 8081
CMD ["java", "-jar", "fees-api.jar"]
