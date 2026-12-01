pipeline {
    agent { label 'built-in' }

    environment {
        PACKAGE_NAME = 'count-files'
        DEBIAN_FRONTEND = 'noninteractive'
        DEBFULLNAME = 'Jenkins CI'
        DEBEMAIL = 'jenkins@localhost'
        EDITOR = 'true'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                sh 'ls -la'
            }
        }

        stage('Determine Version') {
            steps {
                script {
                    env.PACKAGE_VERSION = sh(
                        script: "git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || echo 1.0",
                        returnStdout: true
                    ).trim()
                    if (!env.PACKAGE_VERSION) {
                        env.PACKAGE_VERSION = '1.0'
                    }
                    env.FULL_VERSION = "${env.PACKAGE_VERSION}.${env.BUILD_NUMBER}"
                    currentBuild.displayName = "#${env.BUILD_NUMBER} v${env.FULL_VERSION}"
                }
                echo "Package version: ${env.PACKAGE_VERSION}"
                echo "Build version: ${env.FULL_VERSION}"
            }
        }

        stage('Static Analysis') {
            agent {
                docker {
                    image 'ubuntu:latest'
                    args '-u root'
                    label 'built-in'
                }
            }
            steps {
                sh '''
                    apt-get update
                    apt-get install -y shellcheck
                    shellcheck count_files.sh
                    echo "ShellCheck passed"
                    chown -R 1000:1000 ${WORKSPACE}
                '''
            }
        }

        stage('Test Script') {
            steps {
                sh 'chmod +x count_files.sh'
                sh 'bash -n count_files.sh'
                sh './count_files.sh'
            }
        }

        stage('Build Packages') {
            parallel {
                stage('Build RPM') {
                    agent {
                        docker {
                            image 'fedora:latest'
                            args '-u root'
                            label 'built-in'
                        }
                    }
                    steps {
                        sh '''
                            dnf install -y rpm-build rpmdevtools
                            rpmdev-setuptree
                            mkdir -p ~/rpmbuild/SOURCES/${PACKAGE_NAME}-${PACKAGE_VERSION}
                            cp count_files.sh ~/rpmbuild/SOURCES/${PACKAGE_NAME}-${PACKAGE_VERSION}/
                            cd ~/rpmbuild/SOURCES
                            tar czf ${PACKAGE_NAME}-${PACKAGE_VERSION}.tar.gz ${PACKAGE_NAME}-${PACKAGE_VERSION}
                            cp ${WORKSPACE}/packaging/rpm/count-files.spec ~/rpmbuild/SPECS/
                            sed -i "s|^Version:.*|Version:        ${PACKAGE_VERSION}|" ~/rpmbuild/SPECS/count-files.spec
                            sed -i "s|^Release:.*|Release:        ${BUILD_NUMBER}%{?dist}|" ~/rpmbuild/SPECS/count-files.spec
                            rpmbuild -ba ~/rpmbuild/SPECS/count-files.spec
                            cp ~/rpmbuild/RPMS/noarch/*.rpm ${WORKSPACE}/
                            chown -R 1000:1000 ${WORKSPACE}
                        '''
                        stash includes: '*.rpm', name: 'rpm-package'
                    }
                }

                stage('Build DEB') {
                    agent {
                        docker {
                            image 'ubuntu:latest'
                            args '-u root'
                            label 'built-in'
                        }
                    }
                    steps {
                        sh '''
                            apt-get update
                            apt-get install -y build-essential debhelper devscripts
                            mkdir -p build/${PACKAGE_NAME}-${FULL_VERSION}
                            cp count_files.sh build/${PACKAGE_NAME}-${FULL_VERSION}/
                            cp -r packaging/deb/debian build/${PACKAGE_NAME}-${FULL_VERSION}/
                            chmod +x build/${PACKAGE_NAME}-${FULL_VERSION}/debian/rules
                            cd build/${PACKAGE_NAME}-${FULL_VERSION}
                            dch -b -v ${FULL_VERSION} -D unstable "Automated build ${BUILD_NUMBER}"
                            dpkg-buildpackage -us -uc -b
                            cp ../*.deb ${WORKSPACE}/
                            chown -R 1000:1000 ${WORKSPACE}
                        '''
                        stash includes: '*.deb', name: 'deb-package'
                    }
                }
            }
        }

        stage('Test Installation') {
            parallel {
                stage('Test RPM') {
                    agent {
                        docker {
                            image 'oraclelinux:8'
                            args '-u root'
                            label 'built-in'
                        }
                    }
                    steps {
                        unstash 'rpm-package'
                        sh '''
                            dnf install -y gawk findutils
                            rpm -ivh ${PACKAGE_NAME}-*.rpm
                            count_files
                            rpm -e ${PACKAGE_NAME}
                            chown -R 1000:1000 ${WORKSPACE}
                        '''
                    }
                }

                stage('Test DEB') {
                    agent {
                        docker {
                            image 'ubuntu:latest'
                            args '-u root'
                            label 'built-in'
                        }
                    }
                    steps {
                        unstash 'deb-package'
                        sh '''
                            apt-get update
                            dpkg -i ${PACKAGE_NAME}_*.deb || apt-get install -f -y
                            count_files
                            apt-get remove -y ${PACKAGE_NAME}
                            chown -R 1000:1000 ${WORKSPACE}
                        '''
                    }
                }
            }
        }

        stage('Publish to Repository') {
            agent {
                docker {
                    image 'fedora:latest'
                    args '-u root'
                    label 'built-in'
                }
            }
            steps {
                unstash 'rpm-package'
                unstash 'deb-package'
                sh '''
                    dnf install -y createrepo_c dpkg-dev gzip
                    mkdir -p repo/rpm repo/deb
                    cp *.rpm repo/rpm/
                    cp *.deb repo/deb/
                    createrepo_c repo/rpm
                    cd repo/deb
                    dpkg-scanpackages . /dev/null | gzip -9c > Packages.gz
                    cd ${WORKSPACE}
                    tar czf ${PACKAGE_NAME}-repo-${FULL_VERSION}.tar.gz repo
                    ls -lh ${PACKAGE_NAME}-repo-*.tar.gz
                    chown -R 1000:1000 ${WORKSPACE}
                '''
                stash includes: '*-repo-*.tar.gz', name: 'repo-archive'
            }
        }

        stage('Collect Packages') {
            steps {
                unstash 'rpm-package'
                unstash 'deb-package'
                unstash 'repo-archive'
                sh 'ls -lh *.rpm *.deb *-repo-*.tar.gz'
            }
        }
    }

    post {
        success {
            archiveArtifacts artifacts: '*.rpm, *.deb, *-repo-*.tar.gz', fingerprint: true
            echo "Build ${env.FULL_VERSION} completed successfully!"
            script {
                try {
                    withCredentials([string(credentialsId: 'slack-webhook', variable: 'SLACK_URL')]) {
                        sh '''
                            printf '{"text":"SUCCESS: %s v%s - %s"}' "$JOB_NAME" "$FULL_VERSION" "$BUILD_URL" > slack.json
                            curl -s -X POST -H 'Content-type: application/json' --data @slack.json "$SLACK_URL"
                            rm -f slack.json
                        '''
                    }
                } catch (e) {
                    echo "Slack notification skipped: ${e.message}"
                }
            }
        }
        failure {
            echo 'Build failed!'
            script {
                try {
                    withCredentials([string(credentialsId: 'slack-webhook', variable: 'SLACK_URL')]) {
                        sh '''
                            printf '{"text":"FAILURE: %s #%s - %s"}' "$JOB_NAME" "$BUILD_NUMBER" "$BUILD_URL" > slack.json
                            curl -s -X POST -H 'Content-type: application/json' --data @slack.json "$SLACK_URL"
                            rm -f slack.json
                        '''
                    }
                } catch (e) {
                    echo "Slack notification skipped: ${e.message}"
                }
            }
        }
        cleanup {
            cleanWs()
        }
    }
}
