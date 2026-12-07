// EasyPick CD pipeline: runs on the Ubuntu EC2 VM (Jenkins + Docker on the same host).
// Every run: checkout -> build images on the VM -> deploy with docker compose -> smoke test.
pipeline {
    agent any

    environment {
        COMPOSE_PROJECT_NAME = 'easypick'
        IMAGE_TAG            = "${env.BUILD_NUMBER}"
        // Homebrew Jenkins on a Mac doesn't have Docker on its PATH
        PATH                 = "${env.PATH}:${env.HOME}/.docker/bin:/usr/local/bin:/opt/homebrew/bin"
    }

    options {
        timestamps()
        timeout(time: 40, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    // Check GitHub every ~5 minutes; a new commit on main starts a deploy
    triggers {
        pollSCM('H/5 * * * *')
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                echo 'EasyPick source code downloaded!'
            }
        }

        stage('Check Environment') {
            steps {
                sh 'git --version && docker --version && docker compose version'
            }
        }

        stage('Prepare .env') {
            steps {
                sh '''
                    set -e
                    umask 077
                    # DB password is generated once and kept outside the workspace:
                    # the existing folder on the EC2 VM, or the home folder elsewhere
                    SECRETS_DIR=/var/lib/jenkins/easypick
                    [ -d "$SECRETS_DIR" ] || SECRETS_DIR="$HOME/.easypick"
                    mkdir -p "$SECRETS_DIR"
                    if [ ! -f "$SECRETS_DIR/db.env" ]; then
                        echo "MYSQL_ROOT_PASSWORD=$(openssl rand -hex 24)" > "$SECRETS_DIR/db.env"
                        echo 'Generated a new MySQL root password'
                    fi

                    # Public IP of this EC2 instance (IMDSv2); fall back to localhost
                    TOKEN=$(curl -sf -m 3 -X PUT http://169.254.169.254/latest/api/token \
                              -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' || true)
                    PUBLIC_IP=$(curl -sf -m 3 -H "X-aws-ec2-metadata-token: $TOKEN" \
                              http://169.254.169.254/latest/meta-data/public-ipv4 || true)
                    PUBLIC_IP=${PUBLIC_IP:-localhost}
                    echo "Deploying for host: $PUBLIC_IP"

                    cat "$SECRETS_DIR/db.env" > .env
                    {
                        echo 'MYSQL_DATABASE=easypick'
                        echo "VITE_API_URL=http://$PUBLIC_IP:8000"
                        echo "FRONTEND_URL=http://$PUBLIC_IP:5173"
                    } >> .env
                '''
            }
        }

        stage('Validate Docker Compose') {
            steps {
                sh 'docker compose config -q'
            }
        }

        stage('Build Docker Images') {
            steps {
                // One at a time: the t3.micro only has 1 GB RAM (+2 GB swap)
                sh 'docker compose build backend'
                sh 'docker compose build frontend'
            }
        }

        stage('Deploy EasyPick') {
            steps {
                sh 'docker compose up -d --remove-orphans'
            }
        }

        stage('Smoke Test') {
            steps {
                sh '''
                    for i in $(seq 1 30); do
                        fe=$(curl -s -o /dev/null -w '%{http_code}' http://localhost:5173/ || true)
                        be=$(curl -s -o /dev/null -w '%{http_code}' http://localhost:8000/ || true)
                        echo "frontend=$fe backend=$be"
                        if [ "$fe" = "200" ] && [ "$be" != "000" ]; then exit 0; fi
                        sleep 5
                    done
                    docker compose ps
                    docker compose logs --tail=50 backend
                    exit 1
                '''
            }
        }

        stage('Clean Up Old Images') {
            steps {
                sh 'docker image prune -f'
                sh 'docker compose ps'
            }
        }
    }

    post {
        always {
            sh 'rm -f .env'
        }
        success {
            echo 'EasyPick deployed successfully!'
        }
        failure {
            echo 'EasyPick pipeline failed. Check the console output.'
        }
    }
}
