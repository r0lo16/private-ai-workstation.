"""Private AI 08. Start via Start-PrivateAI.ps1 only."""
import os
import sys
import json
import site
import threading
import secrets
from pathlib import Path


def main():
    root = Path.cwd()
    data = root / 'data'
    site.addsitedir(str(root / 'packages'))
    options = json.loads(sys.stdin.buffer.readline().decode('utf-8-sig'))
    address = 'http://127.0.0.1:18090'
    endpoint = 'http://127.0.0.1:18089/v1'
    os.environ.update(
        FROM_INIT_PY='true', ENV='prod', WEBUI_AUTH='true', WEBUI_URL=address,
        DATA_DIR=str(data), CORS_ALLOW_ORIGIN=address, DEFAULT_LOCALE='en-US',
        ENABLE_OPENAI_API='true', OPENAI_API_BASE_URL=endpoint, OPENAI_API_BASE_URLS=endpoint,
        OPENAI_API_KEYS=options['token'], DEFAULT_MODELS='private-qwen',
        OFFLINE_MODE='true', HF_HUB_OFFLINE='1', HF_HUB_DISABLE_TELEMETRY='1',
        HF_HOME=str(root / 'hf'), ANONYMIZED_TELEMETRY='false', DO_NOT_TRACK='true',
        SAFE_MODE='true', CUDA_VISIBLE_DEVICES='-1', NO_PROXY='127.0.0.1,localhost',
        EMBEDDING_MODEL='', RAG_EMBEDDING_MODEL='', ENABLE_PERSISTENT_CONFIG='false',
        ENABLE_OLLAMA_API='false', ENABLE_SIGNUP='false', ENABLE_INITIAL_ADMIN_SIGNUP='false',
        ENABLE_OAUTH='false', ENABLE_API_KEYS='false', ENABLE_WEB_SEARCH='false',
        ENABLE_RUNTIMES='false', ENABLE_CODE_EXECUTION='false', ENABLE_CODE_INTERPRETER='false',
        ENABLE_COMMUNITY_SHARING='false', ENABLE_MEMORIES='false', ENABLE_VERSION_UPDATE_CHECK='false',
        EMBEDDING_MODEL_TRUST_REMOTE_CODE='false', ENABLE_TOOL_SANDBOX='false',
        ENABLE_DIRECT_CONNECTIONS='false', ENABLE_PROGRAMMATIC_TOOL_CALLING='false',
        ENABLE_EVALUATION_ARENA_MODELS='false', GLOBAL_LOG_LEVEL='ERROR',
    )
    key = data / '.session-key'
    if not key.exists():
        with key.open('x', encoding='ascii') as out:
            out.write(secrets.token_hex(32))
    os.environ['WEBUI_SECRET_KEY'] = key.read_text(encoding='ascii')
    if options.get('password'):
        os.environ.update(WEBUI_ADMIN_EMAIL='admin@example.com',
                          WEBUI_ADMIN_PASSWORD=options['password'], WEBUI_ADMIN_NAME='Operator')
    del options
    import uvicorn
    from open_webui.main import app
    os.environ.pop('WEBUI_ADMIN_PASSWORD', None)
    server = uvicorn.Server(uvicorn.Config(app, host='127.0.0.1', port=18090,
                            loop='none', proxy_headers=False, access_log=False,
                            timeout_graceful_shutdown=8, log_level='error'))

    def watch():
        sys.stdin.buffer.readline()
        server.should_exit = True
    threading.Thread(target=watch, daemon=True).start()
    server.run()


if __name__ == '__main__':
    main()
