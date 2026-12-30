
    stage('Deploy') {
      when { branch 'main' }
      steps { sh './deploy/deploy.sh "$VERSION"' }
    }
