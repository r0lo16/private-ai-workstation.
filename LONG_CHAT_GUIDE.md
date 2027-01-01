# Handling Long Conversations (Capacity vs Usage)

- **Capacity (`n_ctx`)** is the maximum number of tokens the server accepts in a single request (`Fast`: `8,192`, `Standard`: `16,384`, `Long`: `32,768`, `Extended`: `65,536`, `Advanced`: `98,304`, experimental `Ultra`: `131,072`).
- **Usage** is the actual size of what Open WebUI sends on every turn: **system prompt + full conversation history + your new message + reserved space for the reply**.
- Repeating a question inside an already-full chat only increases the history size.

## When to start a new chat

Start a new thread once a topic becomes long or before hitting ~85% of the context window. Ask the model for a compact handoff summary first, then paste it into the new chat:

```text
Summarize our conversation so far into a compact handoff note (max 250 words).
Include:
1. Goal and constraints
2. Decisions already made
3. Exact facts, numbers, or file names that must stay unchanged
4. Open questions / next step
Do not add filler.
```

## Using Ultra
A larger window does not guarantee accurate recall. Put the task and key
constraints near the end. Ask for the source file, section and a short quote
for each critical claim. Verify the cited text and test assumptions with a
question whose answer is absent. Start a clean thread if requirements conflict.
