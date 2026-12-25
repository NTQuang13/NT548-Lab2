pipeline {
    agent any

    environment {
        DOCKER_NAMESPACE = 'ntquang13'
    }

    stages {
        stage('Test') {
            steps {
                sh 'docker build --target test -f microservices/catalog/Dockerfile microservices/catalog'
                sh 'docker build --target test -f microservices/orders/Dockerfile microservices/orders'
            }
        }

        stage('SonarQube') {
            steps {
                withCredentials([string(credentialsId: 'sonarqube-token', variable: 'SONAR_TOKEN')]) {
                    sh '''
                        set +x
                        docker run --rm --network host \
                            --user "$(id -u):$(id -g)" \
                            --tmpfs /tmp:rw,exec,mode=1777 \
                            -e SONAR_HOST_URL=http://127.0.0.1:9000 \
                            -e SONAR_TOKEN \
                            -e SONAR_USER_HOME=/tmp/.sonar \
                            -v "$PWD:/usr/src" \
                            sonarsource/sonar-scanner-cli
                    '''
                }
            }
        }

        stage('Build') {
            steps {
                sh '''
                    docker build --target runtime -t "$DOCKER_NAMESPACE/nt548-catalog:$BUILD_NUMBER" microservices/catalog
                    docker build --target runtime -t "$DOCKER_NAMESPACE/nt548-orders:$BUILD_NUMBER" microservices/orders
                '''
            }
        }

        stage('Push') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub', usernameVariable: 'DOCKERHUB_USER', passwordVariable: 'DOCKERHUB_TOKEN')]) {
                    sh '''
                        set +x
                        printf '%s' "$DOCKERHUB_TOKEN" | docker login -u "$DOCKERHUB_USER" --password-stdin
                        docker push "$DOCKER_NAMESPACE/nt548-catalog:$BUILD_NUMBER"
                        docker push "$DOCKER_NAMESPACE/nt548-orders:$BUILD_NUMBER"
                        docker logout
                    '''
                }
            }
        }

        stage('Deploy') {
            steps {
                withCredentials([file(credentialsId: 'kubeconfig', variable: 'KUBECONFIG')]) {
                    sh '''
                        kubectl config current-context
                        sed -e "s|__CATALOG_IMAGE__|$DOCKER_NAMESPACE/nt548-catalog:$BUILD_NUMBER|g" \
                            -e "s|__ORDERS_IMAGE__|$DOCKER_NAMESPACE/nt548-orders:$BUILD_NUMBER|g" \
                            k8s/microservices.yaml | kubectl apply -f -
                        kubectl rollout status deployment/nt548-catalog --timeout=180s
                        kubectl rollout status deployment/nt548-orders --timeout=180s
                        kubectl get deployments,services -l app=nt548-catalog
                        kubectl get deployments,services -l app=nt548-orders
                    '''
                }
            }
        }
    }
}
