// Adapter Claude (Anthropic) untuk antarmuka callLLM.

import { Anthropic, createAnthropic, friendlyAnthropicError } from "../anthropic.ts";
import type {
  LlmEvent,
  LlmMessage,
  LlmRequest,
  LlmResult,
  LlmStopReason,
  LlmToolCall,
} from "./types.ts";

function toSystem(request: LlmRequest): Anthropic.TextBlockParam[] {
  // Blok `cache: true` diberi cache_control. Blok statis harus diletakkan
  // paling depan; blok dinamis (data pengguna) sesudahnya.
  return request.system.map((block) =>
    block.cache
      ? { type: "text", text: block.text, cache_control: { type: "ephemeral" } }
      : { type: "text", text: block.text }
  );
}

function toMessages(messages: LlmMessage[]): Anthropic.MessageParam[] {
  return messages.map((message): Anthropic.MessageParam => {
    if (message.role === "user") {
      return { role: "user", content: message.content };
    }
    if (message.role === "tool") {
      return {
        role: "user",
        content: message.results.map((result): Anthropic.ToolResultBlockParam => ({
          type: "tool_result",
          tool_use_id: result.callId,
          content: result.content,
          ...(result.isError ? { is_error: true } : {}),
        })),
      };
    }
    // Pesan asisten dari Claude dikirim balik apa adanya (termasuk blok
    // thinking yang wajib menyertai tool_use).
    if (message.raw?.provider === "anthropic") {
      return {
        role: "assistant",
        content: message.raw.data as Anthropic.ContentBlockParam[],
      };
    }
    const blocks: Anthropic.ContentBlockParam[] = [];
    if (message.content.trim()) blocks.push({ type: "text", text: message.content });
    for (const call of message.toolCalls ?? []) {
      blocks.push({ type: "tool_use", id: call.id, name: call.name, input: call.input });
    }
    return { role: "assistant", content: blocks.length ? blocks : message.content };
  });
}

function toTools(request: LlmRequest): Anthropic.Tool[] | undefined {
  if (!request.tools?.length) return undefined;
  return request.tools.map((tool) => ({
    name: tool.name,
    description: tool.description,
    input_schema: tool.inputSchema as Anthropic.Tool.InputSchema,
  }));
}

function mapStop(reason: string | null): LlmStopReason {
  switch (reason) {
    case "end_turn":
    case "stop_sequence":
      return "end";
    case "tool_use":
      return "tool_use";
    case "max_tokens":
      return "max_tokens";
    case "refusal":
      return "refusal";
    default:
      return "other";
  }
}

export async function* callAnthropic(
  request: LlmRequest,
  model: string,
): AsyncGenerator<LlmEvent> {
  const client = createAnthropic();
  const tools = toTools(request);
  try {
    const stream = client.messages.stream({
      model,
      max_tokens: request.maxTokens,
      ...(request.effort ? { output_config: { effort: request.effort } } : {}),
      system: toSystem(request),
      messages: toMessages(request.messages),
      ...(tools ? { tools } : {}),
      ...(tools && request.toolChoice === "none" ? { tool_choice: { type: "none" as const } } : {}),
    });

    let text = "";
    for await (const event of stream) {
      if (event.type === "content_block_delta" && event.delta.type === "text_delta") {
        text += event.delta.text;
        yield { type: "text", text: event.delta.text };
      }
    }

    const message = await stream.finalMessage();
    if (message.stop_reason === "refusal") {
      console.warn("anthropic refusal", message.stop_details);
    }
    const toolCalls: LlmToolCall[] = message.content
      .filter((block): block is Anthropic.ToolUseBlock => block.type === "tool_use")
      .map((block) => ({
        id: block.id,
        name: block.name,
        input: (block.input ?? {}) as Record<string, unknown>,
      }));

    const result: LlmResult = {
      provider: "anthropic",
      model: message.model,
      stopReason: mapStop(message.stop_reason),
      rawStopReason: message.stop_reason,
      text,
      toolCalls,
      usage: {
        inputTokens: message.usage.input_tokens,
        outputTokens: message.usage.output_tokens,
        cacheReadTokens: message.usage.cache_read_input_tokens ?? 0,
        cacheWriteTokens: message.usage.cache_creation_input_tokens ?? 0,
      },
      assistantMessage: {
        role: "assistant",
        content: text,
        toolCalls,
        raw: { provider: "anthropic", data: message.content },
      },
    };
    yield { type: "done", result };
  } catch (error) {
    console.error("anthropic call failed", error);
    throw friendlyAnthropicError(error);
  }
}
