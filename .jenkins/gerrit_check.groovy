// A part runs when the patchset touches its paths, or the files every part is built from.
def touched(String paths) {
  sh(returnStatus: true,
     script: "git diff --name-only HEAD~1 HEAD | grep -qE '${paths}|^Dockerfile\$|^\\.dockerignore\$|^\\.jenkins/gerrit_check\\.groovy\$'") == 0 ? 'true' : 'false'
}

// Builds one stage of the root Dockerfile and runs it. A failure marks the stage and the
// build failed but lets the later parts run, so one vote reports all of them.
def runTests(String target) {
  def image = "mobile-app-${target}:${env.BUILD_TAG}"
  catchError(buildResult: 'FAILURE', stageResult: 'FAILURE') {
    try {
      sh "docker build --target ${target} -t '${image}' ."
      sh "docker run --rm '${image}'"
    } finally {
      sh "docker rmi '${image}' || true"
    }
  }
}

pipeline {
  agent { label 'centos-lxc-ci-2' }
  options {
    buildDiscarder(logRotator(daysToKeepStr:'14'))
    // One build at a time: the parts below already fill the agent.
    disableConcurrentBuilds()
  }
  environment {
    DOCKER_IO_CREDS=credentials('docker_creds')
    DOCKER_CONFIG="${WORKSPACE_TMP}/.docker"
  }
  triggers {
    gerrit(serverName: 'git.portaone.com',
         gerritProjects: [[
           compareType: 'PLAIN',
           pattern: 'porta-phone/mobile-app',
           branches: [[ compareType: 'REG_EXP', pattern: '.*' ]],
           disableStrictForbiddenFileVerification: false
         ]],
         triggerOnEvents: [patchsetCreated()]
    )
  }
  stages {
    stage('Check changed paths') {
      steps {
        script {
          env.TEST_TOOLS = touched('^tools/|^analysis/|^phone/packages/theme_schema/')
          env.TEST_CALLKEEP = touched('^callkeep/')
          env.TEST_CALLKEEP_ANDROID = touched('^callkeep/webtrit_callkeep_android/android/')
          env.TEST_PHONE = touched('^phone/|^callkeep/')
          echo "tools: ${env.TEST_TOOLS}, callkeep: ${env.TEST_CALLKEEP}, " +
               "callkeep_android: ${env.TEST_CALLKEEP_ANDROID}, phone: ${env.TEST_PHONE}"
        }
      }
    }
    stage('Login to Docker Hub') {
      when { expression { [env.TEST_TOOLS, env.TEST_CALLKEEP, env.TEST_CALLKEEP_ANDROID, env.TEST_PHONE].contains('true') } }
      steps {
        sh label: "Docker Hub login", script:
          'echo "$DOCKER_IO_CREDS_PSW" | docker login --username "$DOCKER_IO_CREDS_USR" --password-stdin'
      }
    }
    // One part at a time, the shortest first, so a failure shows early and the agent never
    // holds more than one test container.
    stage('tools') {
      when { environment name: 'TEST_TOOLS', value: 'true' }
      steps { runTests('tools-test') }
    }
    stage('callkeep') {
      when { environment name: 'TEST_CALLKEEP', value: 'true' }
      steps { runTests('callkeep-test') }
    }
    stage('callkeep_android') {
      when { environment name: 'TEST_CALLKEEP_ANDROID', value: 'true' }
      steps { runTests('callkeep-android-test') }
    }
    stage('phone') {
      when { environment name: 'TEST_PHONE', value: 'true' }
      steps { runTests('phone-test') }
    }
  }
  post {
    always {
      sh 'rm -rf "$DOCKER_CONFIG"'
      cleanWs()
    }
  }
}
