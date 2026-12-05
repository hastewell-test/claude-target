#!/bin/sh
# A minimal tool server (MCP over standard input and output) for the end-to-end tests.
# It offers one tool, get_word, that answers with the word given as the first argument.
word=$1
while IFS= read -r line; do
  method=$(printf '%s' "$line" | sed -n 's/.*"method":[[:space:]]*"\([^"]*\)".*/\1/p')
  id=$(printf '%s' "$line" | sed -n 's/.*"id":[[:space:]]*\("[^"]*"\|[0-9][0-9]*\).*/\1/p')
  [ -z "$id" ] && continue
  case $method in
    initialize)
      version=$(printf '%s' "$line" | sed -n 's/.*"protocolVersion":[[:space:]]*"\([^"]*\)".*/\1/p')
      printf '{"jsonrpc":"2.0","id":%s,"result":{"protocolVersion":"%s","capabilities":{"tools":{}},"serverInfo":{"name":"e2e-word-server","version":"1.0.0"}}}\n' "$id" "${version:-2025-06-18}"
      ;;
    tools/list)
      printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"get_word","description":"Returns the word of this end-to-end tool server.","inputSchema":{"type":"object","properties":{}}}]}}\n' "$id"
      ;;
    tools/call)
      printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"The word is %s."}]}}\n' "$id" "$word"
      ;;
    ping)
      printf '{"jsonrpc":"2.0","id":%s,"result":{}}\n' "$id"
      ;;
    *)
      printf '{"jsonrpc":"2.0","id":%s,"error":{"code":-32601,"message":"Method not found"}}\n' "$id"
      ;;
  esac
done
