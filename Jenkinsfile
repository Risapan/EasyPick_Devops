// EasyPick CI pipeline: runs on the Mac Jenkins (job "EasyPick", http://localhost:8080).
// Checks the code, builds the images, tests a throwaway copy of the stack,
// updates the app on this Mac (http://localhost:5173), then pushes the images to Docker Hub.
// The EC2 deployment is separate: see Jenkinsfile, run by Jenkins on the EC2 VM.
pipeline {
    agent any

    environment {
        // brew-service Jenkins doesn't inherit the shell PATH (docker, node, npm)
        PATH                 = "${env.HOME}/.docker/bin:/usr/local/bin:/opt/homebrew/bin:${env.PATH}"
        // Unique per build, so cleanup can only ever remove this build's containers and data
        COMPOSE_PROJECT_NAME = "easypick-ci-${env.BUILD_NUMBER}"
        COMPOSE_FILE         = 'compose.yaml'
        IMAGE_TAG            = "ci-${env.BUILD_NUMBER}"
        // Throwaway values for the test stack; no real credentials are needed
        MYSQL_ROOT_PASSWORD  = "ci-only-${env.BUILD_NUMBER}"
        MYSQL_DATABASE       = 'easypick'
        FRONTEND_URL         = 'http://localhost:5173'
        // Jenkins credential ID (Username with password: Docker Hub username + access token).
        // This is only the ID; the token itself stays in Jenkins > Credentials.
        DOCKERHUB_CREDS_ID   = '5487e2f0-b191-4d44-ac76-5e0bcc6f853b'
    }

    options {
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        disableConcurrentBuilds()
        skipDefaultCheckout()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    triggers {
        pollSCM('H/5 * * * *')
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Check Environment') {
            steps {
                sh 'git --version && node --version && npm --version && docker compose version'
                sh '''
                    docker info >/dev/null 2>&1 || {
                        echo 'ERROR: Docker is not running. Start Docker Desktop, then build again.'
                        exit 1
                    }
                '''
            }
        }

        stage('Code Checks') {
            parallel {
                stage('Backend') {
                    steps {
                        dir('Backend') {
                            sh 'npm ci --no-fund --no-audit'
                            sh 'find . -name "*.js" -not -path "./node_modules/*" -print0 | xargs -0 -n1 node --check'
                            sh 'npm audit --omit=dev --audit-level=critical'
                        }
                    }
                }
                stage('Frontend') {
                    steps {
                        dir('Frontend') {
                            sh 'npm ci --no-fund --no-audit'
                            sh 'npm run lint'
                            sh 'npm run build'
                            sh 'npm audit --omit=dev --audit-level=critical'
                        }
                    }
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                sh 'docker compose config -q'
                sh 'docker compose build'
            }
        }

        stage('Integration Test') {
            steps {
                sh '''
                    docker compose up -d
                    ./scripts/ci-smoke-test.sh \
                        "http://$(docker compose port backend 8000)" \
                        "http://$(docker compose port frontend 80)"
                '''
            }
            post {
                failure {
                    sh 'docker compose ps -a; docker compose logs --tail=50 || true'
                }
            }
        }

        // The stages below are only reached when every check above passed.
        // Runs before the push, so a slow upload doesn't delay the local app.
        stage('Deploy to localhost') {
            environment {
                // The persistent local app: same project name (and database volume)
                // as a manual `docker compose up` in the repo
                COMPOSE_PROJECT_NAME = 'easypick_devops'
                COMPOSE_FILE         = 'compose.yaml'
            }
            steps {
                // Must match the password the local MySQL volume was created with
                withCredentials([string(credentialsId: 'mysql-root-password', variable: 'MYSQL_ROOT_PASSWORD')]) {
                    sh './scripts/ci-deploy-local.sh'
                }
            }
        }

        stage('Push to Docker Hub') {
            steps {
                withCredentials([usernamePassword(credentialsId: env.DOCKERHUB_CREDS_ID,
                                                  usernameVariable: 'DOCKERHUB_USER',
                                                  passwordVariable: 'DOCKERHUB_TOKEN')]) {
                    sh './scripts/ci-push-images.sh'
                }
            }
        }
    }

    post {
        always {
            // Removes only this build's containers, test database and images
            sh '''
                docker compose down -v --remove-orphans || true
                docker image rm "risapan07/easypick-frontend:$IMAGE_TAG" "risapan07/easypick-backend:$IMAGE_TAG" || true
            '''
        }
        success {
            echo 'EasyPick CI passed. App: http://localhost:5173'
        }
        failure {
            echo 'EasyPick CI failed. Check the console output.'
        }
    }
}
