pipeline {
    agent any

    triggers { githubPush() }

    stages {
        stage('Validar configuración') {
            steps {
                sh 'NVIDIA_API_KEY= SEARXNG_SECRET=ci-placeholder docker compose --env-file .env.example config --quiet'
                script {
                    def compose = readJSON text: sh(
                        script: 'NVIDIA_API_KEY= SEARXNG_SECRET=ci-placeholder docker compose --env-file .env.example config --format json',
                        returnStdout: true
                    )
                    compose.services.each { name, service ->
                        if (service.privileged || service.ports?.any { it.host_ip != '127.0.0.1' } ||
                            service.volumes?.any { it.type == 'bind' && (!it.read_only || it.source.endsWith('.sock')) }) {
                            error "Exposición inesperada en ${name}"
                        }
                        if (!service.read_only || !service.cap_drop.contains('ALL') ||
                            !service.security_opt.contains('no-new-privileges:true')) {
                            error "Falta aislamiento en ${name}"
                        }
                    }
                    def config = readYaml file: 'continue/config.example.yaml'
                    if (config.schema != 'v1' || !config.models) {
                        error 'La plantilla de Continue debe declarar schema v1 y modelos.'
                    }
                    readYaml file: 'continue/config.yaml'
                    def search = readYaml file: 'searxng/settings.yml'
                    if (!search.search.formats.contains('json')) {
                        error 'Open WebUI requiere el formato JSON de SearXNG.'
                    }
                }
            }
        }

        stage('Validar Estructura N.O.V.A.') {
            steps {
                sh '''
                    set -eu
                    test -f docker-compose.yml
                    test -f modelfiles/Modelfile
                    test -f .continuerules
                    grep -q "FROM qwen2.5-coder:1.5b" modelfiles/Modelfile
                    grep -q "nova-jenkins" docker-compose.yml
                    grep -q "nova-ollama" docker-compose.yml
                    grep -q "nova-webui" docker-compose.yml
                '''
            }
        }
    }

    post {
        success {
            echo 'Validación de estructura de N.O.V.A. completada sin errores.'
        }
        failure {
            echo 'Fallo en la validación de configuración de N.O.V.A.'
        }
    }
}