import QtQuick

ApiStrategy {
    property bool inProgressBlock: false

    function buildEndpoint(model: AiModel): string {
        return "sophia://ask";
    }

    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) {
        const payloadMessages = [];
        for (let i = 0; i < messages.length; i++) {
            const m = messages[i];
            const role = m.role === "user" ? "user" : "assistant";
            const content = m.rawContent ?? "";
            if (content.length === 0) continue;
            payloadMessages.push({
                "role": role,
                "content": content
            });
        }
        if (filePath && filePath.length > 0) {
            let lastUserIdx = -1;
            for (let i = payloadMessages.length - 1; i >= 0; i--) {
                if (payloadMessages[i].role === "user") {
                    lastUserIdx = i;
                    break;
                }
            }
            const attachmentNote = `[Attached file: ${filePath}]`;
            if (lastUserIdx >= 0) {
                payloadMessages[lastUserIdx].content += `\n\n${attachmentNote}`;
            } else {
                payloadMessages.push({
                    "role": "user",
                    "content": attachmentNote
                });
            }
        }
        return {
            "messages": payloadMessages
        };
    }

    function buildAuthorizationHeader(apiKeyEnvVarName: string): string {
        return "";
    }

    function _openThinkBlock(message: AiMessageData) {
        if (inProgressBlock) return;
        inProgressBlock = true;
        const prefix = message.rawContent.length > 0 ? "\n\n<think>\n" : "<think>\n";
        message.rawContent += prefix;
        message.content += prefix;
    }

    function _closeThinkBlock(message: AiMessageData) {
        if (!inProgressBlock) return;
        inProgressBlock = false;
        const suffix = "</think>\n\n";
        message.rawContent += suffix;
        message.content += suffix;
    }

    function parseProgressLine(line: string, message: AiMessageData) {
        const clean = line.trim();
        if (!clean) return;
        _openThinkBlock(message);
        const chunk = clean + "\n";
        message.rawContent += chunk;
        message.content += chunk;
    }

    function parseResponseLine(line: string, message: AiMessageData): var {
        const trimmed = line.trim();
        if (!trimmed) return {};
        try {
            const obj = JSON.parse(trimmed);
            if (obj.type === "delta") {
                _closeThinkBlock(message);
                const text = obj.text ?? "";
                message.rawContent += text;
                message.content += text;
                return {};
            }
            if (obj.type === "tool") {
                _openThinkBlock(message);
                const argsText = JSON.stringify(obj.arguments ?? {});
                const status = obj.ok ? "ok" : "failed";
                const chunk = `Tool \`${obj.name}\` (${argsText}) -> ${status} (${obj.duration_ms ?? 0}ms)\n`;
                message.rawContent += chunk;
                message.content += chunk;
                return {};
            }
            if (obj.type === "error") {
                _closeThinkBlock(message);
                const errText = `\n\n**Error**: ${obj.message ?? "Unknown error"}`;
                message.rawContent += errText;
                message.content += errText;
                return { finished: true };
            }
            if (obj.type === "done") {
                _closeThinkBlock(message);
                return { finished: true };
            }
        } catch (e) {
            // Fall through to plain-text append for non-JSON output.
        }
        _closeThinkBlock(message);
        const fallbackChunk = (message.rawContent.length > 0 ? "\n" : "") + line;
        message.rawContent += fallbackChunk;
        message.content += fallbackChunk;
        return {};
    }

    function onRequestFinished(message: AiMessageData): var {
        _closeThinkBlock(message);
        return { finished: true };
    }

    function reset() {
        inProgressBlock = false;
    }
}
