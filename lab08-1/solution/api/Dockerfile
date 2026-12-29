FROM maven:3.9-eclipse-temurin-21
WORKDIR /app
COPY pom.xml .
RUN mvn -q -B dependency:go-offline
COPY src ./src
RUN mvn -q -B package
EXPOSE 8081
CMD ["java", "-jar", "target/fees-api.jar"]
