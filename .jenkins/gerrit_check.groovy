// A part runs when the patchset touches its paths, or the files every part is built from.
def touched(String paths) {
  sh(returnStatus: true,
     script: "git diff --name-only HEAD~1 HEAD | grep -qE '${paths}|^Dockerfile\$|^\\.dockerignore\$|^\\.jenkins/gerrit_check\\.groovy\$'") == 0 ? 'true' : 'false'
}

// Builds one stage of the root Dockerfile, copies the patchset's files under [paths] into
// /src of a container of it and runs it. Only tracked files go in (git archive), so no
// .dart_tool or build/ left in a working tree replaces the image's. The image holds the toolchain and the dependencies only, so it comes
// from the cache until a manifest changes; with the sources in it, every run would build
// and export a new image of the whole tree. A failure marks the stage and the build failed
// but lets the later parts run, so one vote reports all of them.
def runTests(String target, List<String> paths, List<String> envVars = []) {
  def image = "mobile-app-${target}:${env.BUILD_TAG}"
  def container = ''
  catchError(buildResult: 'FAILURE', stageResult: 'FAILURE') {
    try {
      sh "docker build --target ${target} -t '${image}' ."
      container = sh(returnStdout: true,
          script: "docker create ${envVars.collect { "-e '${it}'" }.join(' ')} '${image}'").trim()
      sh "git archive --format=tar HEAD ${paths.join(' ')} | docker cp - '${container}:/src/'"
      sh "docker start --attach '${container}'"
    } finally {
      if (container) {
        sh "docker rm --force '${container}' || true"
      }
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
          // The Dart tests of callkeep and phone see only Dart code, assets and pubspecs, plus
          // the few files they read by path (the app's manifests, theme_schema's bin/): a
          // change to Kotlin, Objective-C, docs, the callkeep example or the phone device
          // tests (integration_test, patrol_test) cannot change what they see.
          env.TEST_CALLKEEP = touched('^callkeep/[^/]+/(lib|test)/|^callkeep/[^/]+/pubspec\\.(yaml|lock)\$')
          env.TEST_CALLKEEP_ANDROID = touched('^callkeep/webtrit_callkeep_android/android/')
          env.TEST_PHONE = touched('^phone/(lib|test|assets)/|^phone/pubspec\\.(yaml|lock)\$|^phone/android/app/src/main/AndroidManifest\\.xml\$|^phone/ios/Runner/Info\\.plist\$|^phone/packages/(.*/)?(lib|test|assets|bin)/|^phone/packages/(.*/)?pubspec\\.(yaml|lock)\$|^callkeep/[^/]+/lib/|^callkeep/[^/]+/pubspec\\.(yaml|lock)\$')
          // The packages never import from phone/lib and do not use callkeep; they share
          // phone's pubspec.lock, as members of its pub workspace.
          env.TEST_PHONE_PACKAGES = touched('^phone/packages/(.*/)?(lib|test|assets|bin)/|^phone/packages/(.*/)?pubspec\\.(yaml|lock)\$|^phone/pubspec\\.(yaml|lock)\$')
          echo "tools: ${env.TEST_TOOLS}, callkeep: ${env.TEST_CALLKEEP}, " +
               "callkeep_android: ${env.TEST_CALLKEEP_ANDROID}, phone: ${env.TEST_PHONE}, " +
               "phone packages: ${env.TEST_PHONE_PACKAGES}"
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
      steps {
        runTests('tools-test', ['tools', 'analysis', 'phone/packages/theme_schema'])
      }
    }
    stage('callkeep') {
      when { environment name: 'TEST_CALLKEEP', value: 'true' }
      steps { runTests('callkeep-test', ['callkeep']) }
    }
    stage('callkeep_android') {
      when { environment name: 'TEST_CALLKEEP_ANDROID', value: 'true' }
      steps { runTests('callkeep-android-test', ['callkeep']) }
    }
    stage('phone') {
      when { environment name: 'TEST_PHONE', value: 'true' }
      steps {
        runTests('phone-test', ['phone', 'callkeep'],
                 ["PHONE_PACKAGE_TESTS=${env.TEST_PHONE_PACKAGES}"])
      }
    }
  }
  post {
    always {
      sh 'rm -rf "$DOCKER_CONFIG"'
      cleanWs()
    }
  }
}
