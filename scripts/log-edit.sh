#!/bin/bash
# PostToolUse hook: Write/Edit後にファイルの構文チェックを実行する
# 対応: .py, .json, .yaml/.yml
# エラーがあれば exit 2 でClaudeにフィードバックし修正を促す

INPUT=$(cat)
PARSED=$(echo "$INPUT" | python3 -c "
import sys, json
data = json.load(sys.stdin)
inp = data.get('tool_input', {})
print(data.get('tool_name', 'unknown'))
print(inp.get('file_path', inp.get('path', '')))
print(data.get('cwd', '.'))
" 2>/dev/null)

TOOL_NAME=$(echo "$PARSED" | sed -n '1p')
FILE_PATH=$(echo "$PARSED" | sed -n '2p')
CWD=$(echo "$PARSED" | sed -n '3p')

if [ -z "$FILE_PATH" ] || [ ! -f "$FILE_PATH" ]; then
  exit 0
fi

LOG_FILE="${CWD}/hook-log.txt"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

EXT="${FILE_PATH##*.}"

case "$EXT" in
  py)
    ERROR=$(python3 -c "
import py_compile, sys
try:
    py_compile.compile('$FILE_PATH', doraise=True)
except py_compile.PyCompileError as e:
    print(str(e), file=sys.stderr)
    sys.exit(1)
" 2>&1)
    if [ $? -ne 0 ]; then
      echo "[$TIMESTAMP] FAIL $TOOL_NAME $FILE_PATH: $ERROR" >> "$LOG_FILE"
      echo "Syntax error in $FILE_PATH: $ERROR" >&2
      exit 2
    fi
    echo "[$TIMESTAMP] OK   $TOOL_NAME $FILE_PATH (python syntax check passed)" >> "$LOG_FILE"
    ;;
  json)
    ERROR=$(python3 -c "
import json, sys
try:
    json.load(open('$FILE_PATH'))
except json.JSONDecodeError as e:
    print(str(e), file=sys.stderr)
    sys.exit(1)
" 2>&1)
    if [ $? -ne 0 ]; then
      echo "[$TIMESTAMP] FAIL $TOOL_NAME $FILE_PATH: $ERROR" >> "$LOG_FILE"
      echo "JSON syntax error in $FILE_PATH: $ERROR" >&2
      exit 2
    fi
    echo "[$TIMESTAMP] OK   $TOOL_NAME $FILE_PATH (json syntax check passed)" >> "$LOG_FILE"
    ;;
  yaml|yml)
    if python3 -c "import yaml" 2>/dev/null; then
      ERROR=$(python3 -c "
import yaml, sys
try:
    yaml.safe_load(open('$FILE_PATH'))
except yaml.YAMLError as e:
    print(str(e), file=sys.stderr)
    sys.exit(1)
" 2>&1)
      if [ $? -ne 0 ]; then
        echo "[$TIMESTAMP] FAIL $TOOL_NAME $FILE_PATH: $ERROR" >> "$LOG_FILE"
        echo "YAML syntax error in $FILE_PATH: $ERROR" >&2
        exit 2
      fi
      echo "[$TIMESTAMP] OK   $TOOL_NAME $FILE_PATH (yaml syntax check passed)" >> "$LOG_FILE"
    fi
    ;;
esac

exit 0
