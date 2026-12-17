// Calls any OpenAI-compatible chat API. Default: Groq's free plan with openai/gpt-oss-20b
// (checked 16 Dec 2026: 10 requests/min, 100 requests/day, 8K tokens/min, 200K tokens/day).
// Swap provider with AI_BASE_URL / AI_MODEL / AI_API_KEY, e.g. Gemini's OpenAI-compatible endpoint.
import { env } from './db.ts';

export type ChatMessage = { role: 'system' | 'user'; content: string };

export function aiConfigured(): boolean {
  return !!env('AI_API_KEY');
}

export async function chatJSON<T>(messages: ChatMessage[], opts: { model?: string; maxTokens?: number } = {}): Promise<T> {
  const base = env('AI_BASE_URL', 'https://api.groq.com/openai/v1')!;
  const model = opts.model ?? env('AI_MODEL', 'openai/gpt-oss-20b')!;
  const res = await fetch(`${base}/chat/completions`, {
    method: 'POST',
    headers: { 'Authorization': `Bearer ${env('AI_API_KEY')}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      model,
      messages,
      temperature: 0.2,
      max_tokens: opts.maxTokens ?? 1800,
      response_format: { type: 'json_object' },
    }),
  });
  if (!res.ok) throw new Error(`AI ${res.status}: ${(await res.text()).slice(0, 300)}`);
  const data = await res.json();
  const text: string = data.choices?.[0]?.message?.content ?? '';
  return parseJSON<T>(text);
}

/** Models sometimes wrap JSON in prose or code fences. Take the outermost object. */
export function parseJSON<T>(text: string): T {
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start < 0 || end <= start) throw new Error('AI returned no JSON');
  return JSON.parse(text.slice(start, end + 1)) as T;
}

export function currentModel(): string {
  return env('AI_MODEL', 'openai/gpt-oss-20b')!;
}
