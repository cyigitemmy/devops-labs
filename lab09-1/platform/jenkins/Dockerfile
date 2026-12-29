FROM jenkins/jenkins:2.580.3-lts-jdk21
COPY plugins.txt /usr/share/jenkins/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/plugins.txt
COPY jenkins.yaml /usr/share/jenkins/jenkins.yaml
