"""Offline tests. No WebUI import, database access or model requests."""
import runpy
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock

panel = runpy.run_path(str(Path(__file__).resolve().parents[1] / 'src/AI-08/panel.py'))
status = panel['context_status']


class ChatControls(unittest.IsolatedAsyncioTestCase):
    def install(self, enabled=True):
        self.chat = SimpleNamespace(generate_openai_chat_completion=AsyncMock(return_value='reply'))
        self.middleware = SimpleNamespace(outlet_filter_handler=AsyncMock(return_value='ok'))
        self.generate = self.chat.generate_openai_chat_completion
        panel['install_chat_controls'](self.chat, self.middleware, 98304, enabled)

    def test_capacity(self):
        for size in (8192, 16384, 32768, 65536, 98304, 131072):
            self.assertIn(f'{size-150:,} tokens left', status(dict(input_tokens=100, output_tokens=50), size))

    def test_reasoning_not_counted_twice(self):
        usage = dict(prompt_tokens=7000, completion_tokens=1192, total_tokens=8192,
                     completion_tokens_details={'reasoning_tokens': 1000})
        self.assertIn('0 tokens left', status(usage, 8192))
        self.assertIn('new chat', status(usage, 8192))

    def test_incomplete_or_combined_usage(self):
        for u in (None, {}, dict(prompt_tokens=1, completion_tokens=True),
                  dict(input_tokens=5000, output_tokens=5000),
                  dict(input_tokens=51, prompt_tokens=50, output_tokens=2),
                  dict(input_tokens=50, output_tokens=2, incomplete=True)):
            self.assertIn('unavailable', status(u, 8192))

    async def test_switch_and_stream(self):
        for enabled in (False, True):
            self.install(enabled)
            body = dict(model='private-qwen', stream=True, stream_options={'other': 1})
            self.assertEqual(await self.chat.generate_openai_chat_completion(None, body, None), 'reply')
            sent = self.generate.await_args.kwargs['form_data']
            self.assertEqual(sent['stream_options'], dict(other=1, include_usage=True))
            self.assertIs(sent['chat_template_kwargs']['enable_thinking'], enabled)
            self.assertNotIn('chat_template_kwargs', body)

    async def test_background_task(self):
        self.install()
        body = dict(model='private-qwen', metadata={'task': 'title'})
        await self.chat.generate_openai_chat_completion(None, body, None)
        sent = self.generate.await_args.kwargs['form_data']
        self.assertFalse(sent['chat_template_kwargs']['enable_thinking'])

    async def test_message_scoped_usage(self):
        self.install()
        for chat, count in [('a', 100), ('b', 500), ('a', 200)]:
            emit = AsyncMock()
            ctx = dict(metadata=dict(chat_id=chat, message_id='m'), event_emitter=emit,
                       form_data=dict(model='private-qwen'),
                       assistant_message=dict(usage=dict(prompt_tokens=count, completion_tokens=4)))
            self.assertEqual(await self.middleware.outlet_filter_handler(ctx), 'ok')
            emit.assert_awaited_once()
            event = emit.await_args.args[0]
            self.assertEqual(event['type'], 'status')
            self.assertIn(f'{98304-count-4:,} tokens left', event['data']['description'])


if __name__ == '__main__':
    unittest.main()
