#!/bin/bash
# Paper Deep Read — 进度面板
# 用法: bash scripts/progress.sh [论文目录]
# 默认: papers/looped-world-models-2606.18208

PAPER_DIR="${1:-papers/looped-world-models-2606.18208}"
TRACES="$PAPER_DIR/_traces/v1"
ANALYSIS_HTML="$PAPER_DIR/2606.18208-分析-v1.html"

BOLD='\033[1m'
GREEN='\033[32m'
YELLOW='\033[33m'
BLUE='\033[34m'
CYAN='\033[36m'
RED='\033[31m'
DIM='\033[2m'
RESET='\033[0m'

divider() { printf "%60s\n" | tr ' ' '─'; }

check_file() { [ -f "$1" ] && echo "1" || echo "0"; }
check_size() { [ -f "$1" ] && wc -c < "$1" | tr -d ' ' || echo "0"; }
file_mtime() { [ -f "$1" ] && stat -f "%Sm" -t "%H:%M:%S" "$1" 2>/dev/null || echo "--"; }

A_HTML=$(check_file "$ANALYSIS_HTML")
A_HTML_SIZE=$(check_size "$ANALYSIS_HTML")
A_HTML_TIME=$(file_mtime "$ANALYSIS_HTML")

B_Q1=$(check_file "$TRACES/questions-round1.json")
B_Q1_SIZE=$(check_size "$TRACES/questions-round1.json")
B_Q1_TIME=$(file_mtime "$TRACES/questions-round1.json")
B_Q2=$(check_file "$TRACES/questions-round2.json")
B_Q3=$(check_file "$TRACES/questions-round3.json")

C_A1=$(check_file "$TRACES/answers-round1.json")
C_A1_SIZE=$(check_size "$TRACES/answers-round1.json")
C_A1_TIME=$(file_mtime "$TRACES/answers-round1.json")
C_A2=$(check_file "$TRACES/answers-round2.json")
C_A3=$(check_file "$TRACES/answers-round3.json")

D_E1=$(check_file "$TRACES/evaluation-round1.json")
D_E1_SIZE=$(check_size "$TRACES/evaluation-round1.json")
D_E1_TIME=$(file_mtime "$TRACES/evaluation-round1.json")
D_E2=$(check_file "$TRACES/evaluation-round2.json")
D_E3=$(check_file "$TRACES/evaluation-round3.json")

# 解析评估 JSON
parse_eval() {
  local f="$1"
  if [ -f "$f" ]; then
    python3 -c "
import json,sys
d = json.load(open('$f'))
obj = d.get('objective_pass_rate', '?')
sub = d.get('subjective_average', '?')
w = d.get('overall_pass', False)
dq = d.get('feedback_for_a', {}).get('document_quality_scores', {})
ov = dq.get('overall', '?')
gr = dq.get('grade', '?')
print(f'{obj}|{sub}|{ov}|{gr}|{\"PASS\" if w else \"FAIL\"}')
" 2>/dev/null || echo "?|?|?|?|?"
  fi
}

EVAL1=$(parse_eval "$TRACES/evaluation-round1.json")
EVAL2=$(parse_eval "$TRACES/evaluation-round2.json")
EVAL3=$(parse_eval "$TRACES/evaluation-round3.json")

# ── 渲染 ──
clear 2>/dev/null || true
echo ""
printf "${BOLD}${CYAN}╔══════════════════════════════════════════════════════════╗${RESET}\n"
printf "${BOLD}${CYAN}║${RESET}  ${BOLD}Paper Deep Read — 进度面板${RESET}       ${DIM}$(date '+%H:%M:%S')${RESET}  ${BOLD}${CYAN}║${RESET}\n"
printf "${BOLD}${CYAN}╚══════════════════════════════════════════════════════════╝${RESET}\n"
echo ""
printf "  ${DIM}论文:${RESET} LOOPED WORLD MODELS (arXiv:2606.18208)\n"
printf "  ${DIM}目录:${RESET} $PAPER_DIR\n"
echo ""

# ── Phase 1 ──
printf "${BOLD}Phase 1  准备 + 并行生成${RESET}\n"
divider
if [ "$A_HTML" -eq 1 ]; then
  printf "  ${GREEN}●${RESET} A 分析初稿       ${DIM}%6s bytes  ${RESET}${DIM}%s${RESET}\n" "$A_HTML_SIZE" "$A_HTML_TIME"
else
  printf "  ${YELLOW}◐${RESET} A 分析初稿       ${DIM}生成中...${RESET}\n"
fi

if [ "$A_HTML" -eq 1 ]; then
  printf "  ${GREEN}●${RESET} C→A 可读性       ${DIM}(1轮, A expand)${RESET}\n"
fi

if [ "$B_Q1" -eq 1 ]; then
  printf "  ${GREEN}●${RESET} B 首轮题目       ${DIM}%6s bytes  ${RESET}${DIM}%s${RESET}\n" "$B_Q1_SIZE" "$B_Q1_TIME"
else
  printf "  ${YELLOW}◐${RESET} B 首轮题目       ${DIM}生成中...${RESET}\n"
fi

printf "  ${GREEN}●${RESET} D 论文预读       ${DIM}(跨轮存活)${RESET}\n"
echo ""

# ── Phase 2+3 循环 ──
for round in 1 2 3; do
  case $round in
    1) a_done=$C_A1; e_done=$D_E1; e_data="$EVAL1"
       a_size=$C_A1_SIZE; a_time=$C_A1_TIME
       e_size=$D_E1_SIZE; e_time=$D_E1_TIME;;
    2) a_done=$C_A2; e_done=$D_E2; e_data="$EVAL2"
       a_size=$(check_size "$TRACES/answers-round2.json"); a_time=$(file_mtime "$TRACES/answers-round2.json")
       e_size=$(check_size "$TRACES/evaluation-round2.json"); e_time=$(file_mtime "$TRACES/evaluation-round2.json");;
    3) a_done=$C_A3; e_done=$D_E3; e_data="$EVAL3"
       a_size=$(check_size "$TRACES/answers-round3.json"); a_time=$(file_mtime "$TRACES/answers-round3.json")
       e_size=$(check_size "$TRACES/evaluation-round3.json"); e_time=$(file_mtime "$TRACES/evaluation-round3.json");;
  esac

  # 只有该轮有活动才显示
  show_round=0
  [ "$round" -eq 1 ] && show_round=1
  [ "$a_done" -eq 1 ] && show_round=1
  [ "$e_done" -eq 1 ] && show_round=1

  if [ "$show_round" -eq 1 ]; then
    printf "${BOLD}Phase 2+3  Round $round${RESET}\n"
    divider

    # C 答题
    if [ "$a_done" -eq 1 ]; then
      printf "  ${GREEN}●${RESET} C 闭卷答题       ${DIM}%6s bytes  ${RESET}${DIM}%s${RESET}\n" "$a_size" "$a_time"
    elif [ "$e_done" -eq 0 ]; then
      printf "  ${YELLOW}◐${RESET} C 闭卷答题       ${DIM}进行中...${RESET}\n"
    fi

    # D 评估
    if [ "$e_done" -eq 1 ]; then
      obj_rate=$(echo "$e_data" | cut -d'|' -f1)
      sub_avg=$(echo "$e_data" | cut -d'|' -f2)
      doc_score=$(echo "$e_data" | cut -d'|' -f3)
      doc_grade=$(echo "$e_data" | cut -d'|' -f4)
      verdict=$(echo "$e_data" | cut -d'|' -f5)
      printf "  ${GREEN}●${RESET} D 评估           ${DIM}%6s bytes  ${RESET}${DIM}%s${RESET}\n" "$e_size" "$e_time"
      printf "     ${BLUE}客观题通过率:${RESET} %-6s  ${BLUE}简述题均分:${RESET} %-5s\n" "$obj_rate" "$sub_avg"
      printf "     ${BLUE}文档质量分:${RESET}   %-6s  ${BLUE}评级:${RESET}       %-3s\n" "$doc_score" "$doc_grade"
      if [ "$verdict" = "PASS" ]; then
        printf "     ${GREEN}本轮判定:  ✅ 达标${RESET}\n"
      elif [ "$verdict" = "FAIL" ]; then
        printf "     ${RED}本轮判定:  ❌ 未达标 → 进入下一轮${RESET}\n"
      fi
    elif [ "$a_done" -eq 1 ]; then
      printf "  ${YELLOW}◐${RESET} D 评估           ${DIM}进行中...${RESET}\n"
    fi

    echo ""
  fi
done

# ── 自动修补 ──
A_PATCH_DONE=$(check_file "$TRACES/.auto-patch-done")

printf "${BOLD}自动修补${RESET}\n"
divider

# 检查最后一轮评估是否达标
LAST_EVAL=""
LAST_VERDICT=""
if [ "$D_E3" -eq 1 ]; then
  LAST_EVAL="$EVAL3"; LAST_VERDICT=$(echo "$EVAL3" | cut -d'|' -f5)
elif [ "$D_E2" -eq 1 ]; then
  LAST_EVAL="$EVAL2"; LAST_VERDICT=$(echo "$EVAL2" | cut -d'|' -f5)
elif [ "$D_E1" -eq 1 ]; then
  LAST_EVAL="$EVAL1"; LAST_VERDICT=$(echo "$EVAL1" | cut -d'|' -f5)
fi

if [ -n "$LAST_VERDICT" ] && [ "$LAST_VERDICT" = "PASS" ]; then
  if [ "$A_PATCH_DONE" -eq 1 ]; then
    patch_time=$(file_mtime "$TRACES/.auto-patch-done")
    printf "  ${GREEN}●${RESET} A 自动修补       ${DIM}已完成  ${RESET}${DIM}%s${RESET}\n" "$patch_time"
  else
    printf "  ${YELLOW}◐${RESET} A 自动修补       ${DIM}修补薄弱领域中...${RESET}\n"
  fi
elif [ -n "$LAST_VERDICT" ] && [ "$LAST_VERDICT" = "FAIL" ] && [ "$D_E3" -eq 1 ]; then
  printf "  ${GREEN}●${RESET} A 自动修补       ${DIM}(3轮上限，修补薄弱领域)${RESET}\n"
else
  printf "  ${DIM}⏳${RESET} A 自动修补       ${DIM}等待循环达标${RESET}\n"
fi

echo ""

# ── Phase 4 ──
printf "${BOLD}Phase 4  汇报最终结果${RESET}\n"
divider
if [ "$A_PATCH_DONE" -eq 1 ]; then
  doc_score=$(echo "$LAST_EVAL" | cut -d'|' -f3)
  doc_grade=$(echo "$LAST_EVAL" | cut -d'|' -f4)
  printf "  ${GREEN}●${RESET} 文档评级: ${BOLD}%s${RESET} (%s)\n" "$doc_grade" "$doc_score"
  printf "  ${GREEN}●${RESET} 分析文档: ${DIM}%s${RESET}\n" "$(basename "$ANALYSIS_HTML")"
  echo ""
  printf "  ${GREEN}${BOLD}✅ 全流程完成${RESET}\n"
else
  printf "  ${DIM}⏳${RESET} 等待自动修补完成${RESET}\n"
fi

echo ""
printf "${DIM}提示: 等待期间可随时运行 bash scripts/progress.sh 刷新进度${RESET}\n"
echo ""
