// Loop tool use AI Coach: jalankan LLM, jika berhenti karena tool_use
// jalankan tool di server, kirim tool_result, lalu lanjutkan. Maksimal
// 3 putaran tool per pesan supaya biaya terkendali; setelah itu model
// diminta langsung menjawab (toolChoice "none").

import type {
  LlmEvent,
  LlmMessage,
  LlmRequest,
  LlmResult,
  LlmToolCall,
  LlmToolResult,
  LlmUsage,
} from "../_shared/llm/index.ts";

export const MAX_TOOL_ROUNDS = 3;

export interface TurnDeps {
  call: (request: LlmRequest) => AsyncGenerator<LlmEvent>;
  executeTool: (call: LlmToolCall) => Promise<LlmToolResult>;
  /** Potongan teks untuk di-stream ke aplikasi. */
  onText: (text: string) => void;
}

export interface TurnResult {
  text: string;
  /** Hasil panggilan LLM terakhir (stop reason untuk catatan refusal/terpotong). */
  final: LlmResult | null;
  rounds: number;
  toolCalls: { name: string; isError: boolean }[];
  usage: LlmUsage;
}

export async function runCoachTurn(
  request: LlmRequest,
  deps: TurnDeps,
  maxToolRounds = MAX_TOOL_ROUNDS,
): Promise<TurnResult> {
  const messages: LlmMessage[] = [...request.messages];
  const usage: LlmUsage = { inputTokens: 0, outputTokens: 0, cacheReadTokens: 0, cacheWriteTokens: 0 };
  const toolCalls: TurnResult["toolCalls"] = [];
  const hasTools = !!request.tools?.length;
  let text = "";
  let final: LlmResult | null = null;
  let rounds = 0;

  for (let round = 0; ; round++) {
    rounds = round + 1;
    const forceAnswer = hasTools && round >= maxToolRounds;
    let separated = false;
    let result: LlmResult | null = null;
    for await (
      const event of deps.call({ ...request, messages, ...(forceAnswer ? { toolChoice: "none" } : {}) })
    ) {
      if (event.type === "text") {
        // Pisahkan teks antar-putaran ("Sebentar, aku hitung dulu." lalu jawaban).
        if (!separated && text && !/\s$/.test(text)) {
          text += "\n\n";
          deps.onText("\n\n");
        }
        separated = true;
        text += event.text;
        deps.onText(event.text);
      } else {
        result = event.result;
      }
    }
    if (!result) break;
    final = result;
    usage.inputTokens += result.usage.inputTokens;
    usage.outputTokens += result.usage.outputTokens;
    usage.cacheReadTokens += result.usage.cacheReadTokens;
    usage.cacheWriteTokens += result.usage.cacheWriteTokens;

    if (result.stopReason !== "tool_use" || !result.toolCalls.length || forceAnswer) break;

    messages.push(result.assistantMessage);
    const results = await Promise.all(result.toolCalls.map((call) => deps.executeTool(call)));
    for (const r of results) toolCalls.push({ name: r.name, isError: !!r.isError });
    messages.push({ role: "tool", results });
  }

  return { text, final, rounds, toolCalls, usage };
}
