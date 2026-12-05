pipeline {
    agent any
    options { disableConcurrentBuilds() }
    stages {
        stage('Verify and build on PHP 8.6') {
            steps {
                script {
                    def image = docker.build('balance-sync-ci:php86', '-f Dockerfile.ci .')
                    image.inside {
                        sh '''
                            set -eu
                            export COMPOSER_HOME=/tmp/shared-composer HOME=/tmp
                            composer validate --no-check-publish
                            composer install --no-interaction --prefer-dist --optimize-autoloader
                            composer check-platform-reqs
                            vendor/bin/pest --no-progress
                            composer install --no-dev --no-interaction --prefer-dist --optimize-autoloader --no-scripts
                            composer check-platform-reqs --no-dev
                        '''
                    }
                }
            }
        }
        stage('Deploy') {
            steps {
                tar file: 'site.tar.gz', compress: true, overwrite: true, glob: 'app/**,application,bootstrap/**,box.json,composer.json,composer.lock,config/**,vendor/**'
                withCredentials([sshUserPrivateKey(credentialsId: 'gholle', keyFileVariable: 'SSH_KEY', usernameVariable: 'SSH_USER')]) {
                    sh '''
                        set -eu
                        archive="balance-sync-ci-${GIT_COMMIT}-${BUILD_NUMBER}.tar.gz"
                        digest=$(sha256sum site.tar.gz | cut -d' ' -f1)
                        scp -o StrictHostKeyChecking=yes -o UserKnownHostsFile=.ci/known_hosts -i "$SSH_KEY" site.tar.gz "$SSH_USER@10.100.1.127:$archive"
                        ssh -o StrictHostKeyChecking=yes -o UserKnownHostsFile=.ci/known_hosts -i "$SSH_KEY" "$SSH_USER@10.100.1.127" bash -s -- "$archive" "$digest" "$GIT_COMMIT" < deploy.sh
                    '''
                }
            }
        }
    }
}
