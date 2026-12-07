// EasyPick pipeline: one file for every Jenkins (EC2 server, Mac or Linux).
// Needs only Git and Docker. No .env file and no credentials are required.
//
// On EC2:    build -> deploy publicly. Tests are skipped: the VM has only 1 GB RAM.
// Elsewhere: check -> build -> test -> deploy to localhost:5173 -> push to Docker Hub
//            -> Terraform (AWS server) -> deploy the pushed images to AWS.
def onEc2() {
    return fileExists('/var/lib/jenkins/easypick')
}

pipeline {
    agent any

    environment {
        // Homebrew Jenkins doesn't inherit the shell PATH
        PATH                 = "${env.HOME}/.docker/bin:/usr/local/bin:/opt/homebrew/bin:${env.PATH}"
        // Unique per build, so cleanup can only remove this build's test containers and data.
        // scripts/deploy.sh sets the real project name.
        COMPOSE_PROJECT_NAME = "easypick-ci-${env.BUILD_NUMBER}"
        IMAGE_TAG            = "ci-${env.BUILD_NUMBER}"
        // Keep macOS metadata files out of the archives sent to Docker
        COPYFILE_DISABLE     = '1'
        // S3 bucket holding the Terraform state (create it once, see infra/README.md)
        TF_STATE_BUCKET      = 'easypick-tfstate-risapan07'
    }

    options {
        timestamps()
        timeout(time: 40, unit: 'MINUTES')
        disableConcurrentBuilds()
        skipDefaultCheckout()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    // Check GitHub every ~5 minutes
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
                sh 'git --version && docker --version && docker compose version'
                sh '''
                    docker info >/dev/null 2>&1 || {
                        echo 'ERROR: Jenkins cannot use Docker. Start Docker; on Linux also run: sudo usermod -aG docker jenkins && sudo systemctl restart jenkins'
                        exit 1
                    }
                '''
            }
        }

        // Run inside a Node container, so the Jenkins machine needs no Node install
        stage('Code Checks') {
            when { expression { !onEc2() } }
            parallel {
                stage('Backend') {
                    steps {
                        sh './scripts/ci-code-checks.sh backend'
                    }
                }
                stage('Frontend') {
                    steps {
                        sh './scripts/ci-code-checks.sh frontend'
                    }
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                // One at a time, for the small EC2 VM
                sh '''
                    set +x  # keep the database password out of the build log
                    . ./scripts/host-env.sh
                    docker compose config -q
                    docker compose build backend
                    docker compose build frontend
                '''
            }
        }

        // A throwaway copy of the app, on random free ports
        stage('Integration Test') {
            when { expression { !onEc2() } }
            environment {
                FRONTEND_PORT = '127.0.0.1:0'
                BACKEND_PORT  = '127.0.0.1:0'
            }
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

        stage('Deploy') {
            steps {
                script {
                    if (onEc2()) {
                        sh './scripts/deploy.sh'
                    } else {
                        try {
                            // Must match the password this machine's MySQL volume was created with
                            withCredentials([string(credentialsId: 'mysql-root-password', variable: 'MYSQL_ROOT_PASSWORD')]) {
                                sh './scripts/deploy.sh'
                            }
                        } catch (org.jenkinsci.plugins.credentialsbinding.impl.CredentialNotFoundException e) {
                            echo 'No mysql-root-password credential here: using the default from compose.yaml'
                            sh './scripts/deploy.sh'
                        }
                    }
                }
            }
        }

        // Skipped on a Jenkins that has no Docker Hub login
        stage('Push to Docker Hub') {
            when { expression { !onEc2() } }
            steps {
                script {
                    // Jenkins credential IDs (Docker Hub username + access token), one per
                    // Jenkins server. Only IDs: the tokens stay inside Jenkins.
                    def credentialIds = [
                        '5487e2f0-b191-4d44-ac76-5e0bcc6f853b',
                        '1b8d0f5a-7133-4a83-80e8-ac3c4ef2d464'  // Mac
                    ]
                    def pushed = false
                    for (id in credentialIds) {
                        if (pushed) { break }
                        try {
                            withCredentials([usernamePassword(credentialsId: id,
                                                              usernameVariable: 'DOCKERHUB_USER',
                                                              passwordVariable: 'DOCKERHUB_TOKEN')]) {
                                sh './scripts/ci-push-images.sh'
                            }
                            pushed = true
                            env.IMAGES_PUSHED = 'true'
                        } catch (org.jenkinsci.plugins.credentialsbinding.impl.CredentialNotFoundException e) {
                            echo "Docker Hub credential ${id} is not on this Jenkins"
                        }
                    }
                    if (!pushed) {
                        echo 'No Docker Hub credential on this Jenkins: push skipped'
                    }
                }
            }
        }

        // ---- CD to AWS: only when this build's images are on Docker Hub ----
        // Needs the Jenkins credential "aws-terraform": kind "Username with password",
        // username = AWS access key ID, password = AWS secret access key.
        // A Jenkins without it skips AWS, like the Docker Hub push above.
        stage('Provision AWS (Terraform)') {
            when { expression { !onEc2() && env.IMAGES_PUSHED == 'true' } }
            steps {
                script {
                    try {
                        withCredentials([usernamePassword(credentialsId: 'aws-terraform',
                                             usernameVariable: 'AWS_ACCESS_KEY_ID',
                                             passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
                            sh '''
                                terraform -chdir=infra init -input=false -backend-config="bucket=$TF_STATE_BUCKET"
                                terraform -chdir=infra apply -input=false -auto-approve
                            '''
                        }
                        env.AWS_READY = 'true'
                    } catch (org.jenkinsci.plugins.credentialsbinding.impl.CredentialNotFoundException e) {
                        echo "AWS deploy skipped: ${e.message}"
                    }
                }
            }
        }

        stage('Deploy to AWS') {
            when { expression { env.AWS_READY == 'true' } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'aws-terraform',
                                     usernameVariable: 'AWS_ACCESS_KEY_ID',
                                     passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
                    sh './scripts/ci-deploy-aws.sh'
                }
            }
        }
    }

    post {
        always {
            // Removes only this build's test containers, test database and temporary tags
            sh '''
                docker compose down -v --remove-orphans || true
                docker image rm "risapan07/easypick-frontend:$IMAGE_TAG" "risapan07/easypick-backend:$IMAGE_TAG" || true
            '''
        }
        success {
            echo 'EasyPick pipeline passed'
        }
        failure {
            echo 'EasyPick pipeline failed. Check the console output.'
        }
    }
}
