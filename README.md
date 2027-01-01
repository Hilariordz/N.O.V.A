# N.O.V.A. · Entorno híbrido de IA para desarrollo

| Tarea | Modelo | Dónde se ejecuta |
| --- | --- | --- |
| Autocompletar mientras escribes en VS Code | `qwen2.5-coder:1.5b` en Continue | Ollama local. Funciona sin conexión después de descargarlo. |
| Chat rápido, revisión privada de código y ediciones pequeñas | `gemma3:4b` | Ollama local desde Continue u Open WebUI. Para trabajar offline, deja desactivada la búsqueda web. |
| Arquitectura, refactorizaciones grandes y depuración compleja | `nvidia/nemotron-3-ultra-550b-a55b` | API de NVIDIA. El prompt y el contexto adjunto se envían al proveedor. |
| Buscar fragmentos de tus documentos por significado | `nomic-embed-text` | Ollama calcula los embeddings localmente. Consume memoria cuando está cargado y espacio para el modelo y el índice. |

## Arquitectura

```mermaid
flowchart LR
    VS["VS Code · Continue"] --> O["Ollama"]
    VS --> NV["API de NVIDIA · Nemotron"]
    UI["Open WebUI"] --> O
    UI --> NV
    Docs["READMEs, SQL, documentación"] --> UI
    UI -->|Indexar y recuperar| KB[("Base de conocimiento local")]
    UI -->|Embeddings| O
    UI -->|Consulta web| SX["SearXNG"]
    SX --> Web["Motores de búsqueda"]
    GH["GitHub · push"] --> J["Jenkins · validar configuración"]
```

## 1. Preparar el equipo

Instala Git, Docker con Compose v2, OpenSSL y, para trabajar en el editor, VS Code con Continue. Como punto de partida para desarrollo personal recomendamos **16 GB de memoria unificada** en Apple Silicon. La velocidad depende de la memoria asignada a Docker, el contexto y los servicios simultáneos. Reserva espacio para las imágenes, los tres modelos y los documentos indexados.

## 2. Clonar y configurar NVIDIA

```sh
git clone https://github.com/Hilariordz/N.O.V.A.git
cd N.O.V.A
cp -n .env.example .env
```

Para usar la nube, completa `NVIDIA_API_KEY` en `.env`. Puedes dejarla vacía para trabajar con Ollama. Git ignora ese archivo.

## 3. Arrancar

```sh
./setup.sh
docker compose ps
```

El script genera el secreto de SearXNG en `.env`, arranca Ollama, descarga los modelos ausentes y levanta el resto de los servicios. Puedes repetirlo. Los modelos y los documentos se conservan en volúmenes. Abre `http://localhost:3000`, crea tu usuario y elige un modelo en el chat.

## 4. Consultar documentos o buscar en la web

**Documentos propios.** En Open WebUI abre **Workspace → Knowledge**, crea una colección y carga un README, un esquema SQL de Supabase o la documentación de una API. Si el cargador rechaza la extensión `.sql`, sube una copia como texto plano. Espera a que termine la indexación. Adjunta la colección al chat y pregunta, por ejemplo, «¿Qué columna relaciona pedidos con usuarios? Cita el archivo». Elige Gemma para mantener local todo el recorrido. Si eliges Nemotron, los fragmentos recuperados forman parte del contexto enviado a NVIDIA. [Guía de RAG de Open WebUI](https://docs.openwebui.com/features/rag/)

**Documentación reciente.** Activa **Web Search** en el chat de Open WebUI y pide la documentación de una versión específica, con fuentes. Funciona con el modelo local o el de NVIDIA a través del mismo buscador. SearXNG recibe las consultas por la red interna de Compose y contacta con los motores externos. Esta integración de búsqueda corresponde al chat de Open WebUI. [Configuración de Open WebUI](https://docs.openwebui.com/reference/env-configuration/) · [API de SearXNG](https://docs.searxng.org/dev/search_api.html)

## 5. Configurar Continue

`setup.sh` instala la plantilla híbrida `continue/config.example.yaml` en `~/.continue/config.yaml` cuando configuras NVIDIA. Si dejas la clave vacía, instala la variante local `continue/config.yaml`. Conserva tu configuración existente. Si ya existe, incorpora los modelos que necesites. Para usar Nemotron, define `NVIDIA_API_KEY` en el `.env` del workspace abierto o en `~/.continue/.env`. Abrir N.O.V.A. como workspace permite usar el mismo `.env` que Compose. [Secretos locales de Continue](https://docs.continue.dev/faqs)

```yaml
name: NOVA Local Config
version: 0.0.1
schema: v1

models:
  - name: NOVA Chat (Gemma 3 4B)
    provider: ollama
    model: gemma3:4b
    apiBase: http://localhost:11434
    roles:
      - chat
      - edit
      - apply

  - name: NOVA Autocomplete (Qwen 2.5 Coder 1.5B)
    provider: ollama
    model: qwen2.5-coder:1.5b
    apiBase: http://localhost:11434
    roles:
      - autocomplete

  - name: NOVA Embeddings (Nomic)
    provider: ollama
    model: nomic-embed-text
    apiBase: http://localhost:11434
    roles: [embed]

  - name: NOVA Cloud (Nemotron 3 Ultra)
    provider: openai
    model: nvidia/nemotron-3-ultra-550b-a55b
    apiBase: https://integrate.api.nvidia.com/v1
    apiKey: ${{ secrets.NVIDIA_API_KEY }}
    roles: [chat, edit]
```

## Validación por push con Jenkins

La imagen de `nova-jenkins` incluye Docker Compose, Pipeline, GitHub y el lector YAML. El `Jenkinsfile` valida Compose con valores de prueba, analiza el YAML de Continue y comprueba que SearXNG ofrezca JSON.

1. En Jenkins crea un **Pipeline** con **Pipeline script from SCM**, el repositorio de N.O.V.A., la rama que quieras validar y `Jenkinsfile` como ruta. Ejecuta un primer build para registrar el disparador.
2. En GitHub, en **Settings → Webhooks**, configura el evento **push** con el endpoint HTTPS de tu instalación Jenkins terminado en `/github-webhook/`. GitHub necesita poder alcanzar ese endpoint. La dirección `localhost:8080` solo sirve para acceder desde tu equipo.
3. Comprueba en **Recent deliveries** que GitHub recibe una respuesta correcta y en Jenkins que el build corresponde al commit enviado.

## Troubleshooting

| Síntoma | Qué revisar |
| --- | --- |
| Open WebUI sigue usando el embedding o buscador anterior | Revisa **Admin Settings → Documents** y **Web Search**. Los valores persistidos pueden prevalecer sobre Compose. Selecciona Ollama, `nomic-embed-text` y SearXNG. Si cambiaste de modelo de embeddings, vuelve a indexar las colecciones existentes. |
| SearXNG devuelve 403 o no hay fuentes | Ejecuta `docker compose logs --tail=50 searxng`. Comprueba que `search.formats` incluya `json`, que Web Search esté activo en el chat y que haya salida a Internet. |
| Falta un modelo o Docker se queda sin memoria | Usa `docker compose exec nova-ollama ollama list` y repite `./setup.sh`. Reduce el contexto o los modelos cargados simultáneamente si hay presión de memoria. |
| Nemotron devuelve 401 | Revisa la clave en el archivo correspondiente al cliente. Para Open WebUI, aplica los cambios con `docker compose up -d nova-webui`. [Modelo en NVIDIA](https://build.nvidia.com/nvidia/nemotron-3-ultra-550b-a55b/modelcard) |

Para detener los servicios conservando los datos, usa `docker compose stop`. Para volver a encenderlos, `docker compose up -d`.

## Seguridad de la instalación local

- Abre WebUI en `http://localhost:3000` y Jenkins en `http://localhost:8080`. Continue usa Ollama en `http://localhost:11434`. Los puertos publicados están vinculados a loopback; SearXNG solo se usa desde la red de búsqueda. Usa Docker Engine 28 o posterior para el aislamiento de puertos de loopback. [Puertos publicados en Docker](https://docs.docker.com/engine/network/port-publishing/)
- Crea la primera cuenta de WebUI desde el equipo. El registro posterior está desactivado. La instalación limita los orígenes del navegador y desactiva la ejecución de código del chat y las descargas de URLs privadas. Los ajustes persistidos de una instalación anterior pueden prevalecer: revisa **Admin Settings** tras actualizar. [Endurecimiento de Open WebUI](https://docs.openwebui.com/getting-started/advanced-topics/hardening/)
- Los cuatro servicios persistentes corren como usuarios sin privilegios, con raíz de solo lectura, capacidades Linux retiradas y redes separadas para inferencia, búsqueda y CI. Un contenedor breve, sin red, prepara los propietarios de los volúmenes al arrancar. La clave de sesión de WebUI se guarda en su volumen con los datos.
- Guarda `.env` con permisos `600`. Compose monta el secreto de SearXNG y la clave de NVIDIA únicamente en el servicio que los consume. Continue sigue leyendo la clave del workspace. Un administrador de Docker o del equipo puede leer los volúmenes y las credenciales. Rota una clave expuesta desde NVIDIA y recrea WebUI tras actualizar `.env`. [Modelo de seguridad de Docker](https://docs.docker.com/engine/security/)
- Jenkins valida Compose sin montar el socket del daemon. Configura builds del controlador únicamente para ramas y autores de confianza. Para contribuciones externas usa agentes desechables separados del controlador y de sus credenciales. Si necesitas webhooks, publica únicamente el endpoint autenticado mediante un proxy HTTPS con verificación del secreto de GitHub.
- Dependabot propone actualizaciones semanales de imágenes y acciones. El workflow **Revisar imágenes** ejecuta Grype semanalmente y al cambiar las imágenes; el job falla con hallazgos altos o críticos. Revisa el informe y prueba el cambio de digest antes de actualizar. Para escanear manualmente, usa **Actions → Revisar imágenes → Run workflow** una vez publicado en GitHub.
