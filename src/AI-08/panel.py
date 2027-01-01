"""Private AI 08. Start via Start-PrivateAI.ps1 only."""
import os
import sys
import json
import site
import threading
import secrets
from pathlib import Path


def context_status(usage, capacity):
    """Measure one finished request. Never sum history across chat turns."""
    unknown = 'Context remaining unavailable for this turn'
    if not isinstance(usage, dict) or usage.get('incomplete'):
        return unknown
    counts = []
    for primary, alias in [('prompt_tokens', 'input_tokens'), ('completion_tokens', 'output_tokens')]:
        value = usage.get(primary, usage.get(alias))
        if type(value) is not int or value < 0 or usage.get(alias, value) != value:
            return unknown
        counts.append(value)
    used = sum(counts)
    if not counts[0] or used > capacity or usage.get('total_tokens', used) != used:
        return unknown
    warning = ' · Consider a new chat' if used * 100 >= capacity * 85 else ''
    return (f'{capacity-used:,} tokens left after this turn · {used:,}/{capacity:,} used'
            f' · {counts[0]:,} in + {counts[1]:,} out{warning}')


def install_chat_controls(chat, middleware, capacity, thinking):
    """Process-local adapters for Open WebUI 0.14.3. No edits to installed packages."""
    if type(capacity) is not int or capacity not in (8192, 16384, 32768, 65536, 98304, 131072):
        raise ValueError('Missing verified context')
    if type(thinking) is not bool:
        raise ValueError('Invalid thinking setting')
    generate = chat.generate_openai_chat_completion
    outlet = middleware.outlet_filter_handler

    async def configured_completion(request, form_data, user):
        payload = dict(form_data)
        metadata = payload.get('metadata') or {}
        if payload.get('model') == 'private-qwen':
            options = dict(payload.get('chat_template_kwargs') or {})
            options['enable_thinking'] = thinking and not metadata.get('task')
            payload['chat_template_kwargs'] = options
            if payload.get('stream'):
                payload['stream_options'] = {**(payload.get('stream_options') or {}), 'include_usage': True}
        return await generate(request=request, form_data=payload, user=user)

    async def with_status(ctx):
        result = await outlet(ctx)
        try:
            meta = ctx.get('metadata') or {}
            emit = ctx.get('event_emitter')
            if (emit and meta.get('chat_id') and meta.get('message_id') and not meta.get('task')
                    and not meta.get('subagent') and (ctx.get('form_data') or {}).get('model') == 'private-qwen'):
                usage = (ctx.get('assistant_message') or {}).get('usage')
                text = context_status(usage, capacity)
                await emit({'type': 'status', 'data': {'done': True, 'description': text}})
        except Exception:
            # A status failure must not discard the answer or expose chat details.
            print('Context status unavailable.', file=sys.stderr)
        return result

    chat.generate_openai_chat_completion = configured_completion
    middleware.outlet_filter_handler = with_status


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
        # Extract text locally and include it directly in the chat context.
        BYPASS_EMBEDDING_AND_RETRIEVAL='true', RETRIEVAL_FULL_CONTEXT='true',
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
    capacity, thinking = options['context'], options['thinking']
    del options
    import uvicorn
    from open_webui.main import app
    os.environ.pop('WEBUI_ADMIN_PASSWORD', None)
    from open_webui.utils import chat, middleware
    install_chat_controls(chat, middleware, capacity, thinking)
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
