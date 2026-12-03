# AI Assistant Setup & Deployment Guide (Ollama + FastAPI)

Oversee's `/ai-assistant` backend proxies requests through FastAPI to any **OpenAI-compatible `/v1/chat/completions`** endpoint via `httpx`. By default it targets a local **Ollama** instance (no API key required) and gracefully degrades to deterministic local project analytics if Ollama is stopped or unreachable.

---

## 1. Local Development Setup (Ollama)

### Step 1: Install Ollama
- **Windows:** Download and run the installer from <https://ollama.com/download/windows> (or `winget install Ollama.Ollama`).
- **macOS:** `brew install ollama` or download from <https://ollama.com/download/mac>.
- **Linux:**
  ```bash
  curl -fsSL https://ollama.com/install.sh | sh
  ```

### Step 2: Pull a Recommended Model
Choose based on your RAM/VRAM:
- **Lightweight / fast on CPU (recommended starting point, ~2 GB):**
  ```bash
  ollama pull llama3.2
  ```
- **Better JSON formatting & Vietnamese support (~4.7 GB, 8 GB+ RAM):**
  ```bash
  ollama pull qwen2.5:7b
  ```
  *(Smaller variant for 4–6 GB RAM: `ollama pull qwen2.5:3b`)*

### Step 3: Verify Ollama's OpenAI-Compatible Endpoint
Ollama runs automatically as a background service on port `11434` (if not, run `ollama serve`). Verify it responds:
```bash
curl http://localhost:11434/v1/models
```
You should see JSON listing your pulled model (e.g., `llama3.2`).

### Step 4: Configure `backend/.env`
Add or update these variables in `backend/.env`:
```env
AI_ENABLED=true
AI_BASE_URL=http://localhost:11434/v1
AI_MODEL=llama3.2
AI_API_KEY=
AI_TIMEOUT_SECONDS=60
```
*(If you pulled `qwen2.5:7b`, set `AI_MODEL=qwen2.5:7b`.)*

### Step 5: Restart FastAPI & Verify
Start the backend as usual:
```bash
cd backend
uv run uvicorn app.main:app --reload
```
Open Oversee → any project → **AI Assistant** (`/ai-assistant`). The status pill in the header should show a **green dot** with `llama3.2 · localhost:11434`.

---

## 2. Production VPS Deployment

When you deploy the Oversee backend to a VPS (e.g., DigitalOcean / Ubuntu), you have **two zero-code-change deployment options**:

### Option A: Self-Hosted Ollama on the Same VPS (Private, Free)
Best if your VPS has **8 GB+ RAM** (or a GPU). Keep Ollama bound to `127.0.0.1` so it is **never** exposed to the public internet—only FastAPI calls it locally.

#### A1. Systemd (native install on Ubuntu VPS)
```bash
curl -fsSL https://ollama.com/install.sh | sh
ollama pull qwen2.5:3b   # or llama3.2 (fits comfortably in 8 GB RAM)
```
Verify Ollama listens only on localhost (`127.0.0.1:11434`):
```bash
ss -tlnp | grep 11434
```
Set in your production `backend/.env`:
```env
AI_ENABLED=true
AI_BASE_URL=http://127.0.0.1:11434/v1
AI_MODEL=qwen2.5:3b
AI_API_KEY=
AI_TIMEOUT_SECONDS=90
```

#### A2. Docker Compose (if FastAPI runs in a container)
Add an internal-only `ollama` service to `docker-compose.yml` (no `ports:` exposed publicly):
```yaml
services:
  ollama:
    image: ollama/ollama:latest
    container_name: oversee-ollama
    restart: unless-stopped
    volumes:
      - ollama_data:/root/.ollama
    networks:
      - oversee_net

volumes:
  ollama_data:
```
Pull the model inside the container once:
```bash
docker exec -it oversee-ollama ollama pull llama3.2
```
Then point the containerized FastAPI service at:
```env
AI_BASE_URL=http://ollama:11434/v1
AI_MODEL=llama3.2
AI_TIMEOUT_SECONDS=90
```
*(If FastAPI runs on the VPS host outside Docker, expose `127.0.0.1:11434:11434` on the `ollama` container instead.)*

---

### Option B: Zero-GPU Cloud Provider Switch (Recommended for 1–4 GB RAM VPS)
If your VPS has limited RAM/CPU (e.g., 2 GB Droplet) and Ollama is too slow, you can switch to a hosted OpenAI-compatible provider with **zero code changes**—just change 3 lines in production `backend/.env`:

**Google Gemini (OpenAI-compatible endpoint, free tier available):**
```env
AI_ENABLED=true
AI_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai
AI_MODEL=gemini-2.5-flash
AI_API_KEY=your-gemini-api-key
AI_TIMEOUT_SECONDS=45
```

**Groq (fast free tier):**
```env
AI_ENABLED=true
AI_BASE_URL=https://api.groq.com/openai/v1
AI_MODEL=llama-3.3-70b-versatile
AI_API_KEY=your-groq-api-key
AI_TIMEOUT_SECONDS=30
```

**OpenRouter:**
```env
AI_ENABLED=true
AI_BASE_URL=https://openrouter.ai/api/v1
AI_MODEL=meta-llama/llama-3.2-3b-instruct:free
AI_API_KEY=your-openrouter-api-key
AI_TIMEOUT_SECONDS=45
```

> **Security Note:** Never commit `AI_API_KEY` into Git or expose it to Flutter Web. All LLM calls stay strictly server-side in FastAPI.

---

## 3. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Header badge shows **Local Analytics** (amber dot) | Ollama is not running, wrong `AI_BASE_URL`, or `AI_ENABLED=false`. | Run `curl http://localhost:11434/v1/models` on the backend host and check `AI_BASE_URL` in `backend/.env`. |
| First chat reply falls back after ~60s, second succeeds | Ollama cold-loaded the model from disk into RAM. | Increase `AI_TIMEOUT_SECONDS=90` or pre-warm via `ollama run llama3.2 ""`. |
| Triage / Backlog Audit falls back to local parser | Smaller models (<3B) occasionally emit malformed JSON. | Switch to `qwen2.5:3b`, `qwen2.5:7b`, or `llama3.2` for stronger structured JSON adherence. |
| Reverse proxy (Nginx / Caddy) returns `504 Gateway Timeout` | Proxy default read timeout is 60s while CPU Ollama is still generating. | Set `proxy_read_timeout 120s;` on `/api/v1/projects/` AI routes in Nginx. |
