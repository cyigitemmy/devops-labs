// The path: what happens to every service of our company, from commit to production.
// A service only says:  @Library('path') _   and   service()
def call() {
  pipeline {
    agent { label 'docker' }
    options {
      timestamps()
      timeout(time: 20, unit: 'MINUTES')
      disableConcurrentBuilds()
      buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    stages {
      stage('Prepare') {
        steps {
          writeFile file: '.path/path.sh', text: libraryResource('path.sh')
          script {
            env.NAME = env.GIT_URL.tokenize('/').last() - '.git'
            env.VERSION = sh(script: 'bash .path/path.sh version', returnStdout: true).trim()
            currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.VERSION}"
          }
        }
      }
      stage('Check') { steps { sh 'bash .path/path.sh check' } }
      stage('Test and build') { steps { sh 'bash .path/path.sh build' } }
      stage('Scan') { steps { sh 'bash .path/path.sh scan' } }
      stage('Release') {
        when { branch 'main' }
        steps {
          withCredentials([
            gitUsernamePassword(credentialsId: 'gitea-robot'),
            string(credentialsId: 'cosign-key', variable: 'COSIGN_PRIVATE_KEY'),
            string(credentialsId: 'cosign-password', variable: 'COSIGN_PASSWORD')
          ]) {
            sh 'bash .path/path.sh release'
          }
        }
      }
    }
  }
}
