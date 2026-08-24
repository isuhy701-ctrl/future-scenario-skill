#!/usr/bin/env bash
# 미래 시나리오 리포트 자가 점검 — 계수 가능한 항목 자동 검증
#
# 사용법:
#   bash .claude/skills/future-scenario/references/verify.sh "output/02-real estate news future_scenario.md"
#
# 주의: 이모지(🟢🟡🔴)는 grep 패턴으로 잘 안 잡힌다.
#       시나리오 개수는 "시나리오 —" 로 센다.

set -u
F="${1:-}"

if [ -z "$F" ]; then
  echo "사용법: bash verify.sh <리포트 파일 경로>"
  exit 1
fi
if [ ! -f "$F" ]; then
  echo "파일을 찾을 수 없습니다: $F"
  exit 1
fi

PASS=0
FAIL=0

# 판정 헬퍼: 라벨 / 실제값 / 최소 / 최대(0이면 상한 없음)
chk() {
  local label="$1" val="$2" min="$3" max="$4"
  if [ "$val" -ge "$min" ] && { [ "$max" -eq 0 ] || [ "$val" -le "$max" ]; }; then
    printf '  OK   %-38s %s\n' "$label" "$val"; PASS=$((PASS+1))
  else
    if [ "$max" -eq 0 ]; then
      printf '  FAIL %-38s %s  (기준 %s 이상)\n' "$label" "$val" "$min"
    else
      printf '  FAIL %-38s %s  (기준 %s~%s)\n' "$label" "$val" "$min" "$max"
    fi
    FAIL=$((FAIL+1))
  fi
}

# 판정 헬퍼: 두 값이 일치해야 하는 항목
chk_eq() {
  local label="$1" a="$2" b="$3"
  if [ "$a" -eq "$b" ]; then
    printf '  OK   %-38s %s = %s\n' "$label" "$a" "$b"; PASS=$((PASS+1))
  else
    printf '  FAIL %-38s %s vs %s  (일치해야 함)\n' "$label" "$a" "$b"; FAIL=$((FAIL+1))
  fi
}

echo "=============================================================="
echo " 자가 점검: $F"
echo "=============================================================="

echo ""
echo "[형식]"
grep -q "표기 범례" "$F" \
  && { echo "  OK   표기 범례 있음"; PASS=$((PASS+1)); } \
  || { echo "  FAIL 표기 범례 없음"; FAIL=$((FAIL+1)); }

for s in "## 1." "## 2." "## 3." "## 4." "## 5." "## 6." "## 부록"; do
  grep -q "^$s" "$F" \
    && { printf '  OK   섹션 %s 있음\n' "$s"; PASS=$((PASS+1)); } \
    || { printf '  FAIL 섹션 %s 없음\n' "$s"; FAIL=$((FAIL+1)); }
done

# C·D등급이면 헤더 경고 블록이 있어야 한다 (등급 표기가 없으면 건너뜀)
if grep -q "이 기사의 성격" "$F"; then
  echo "  --   C·D등급 경고 블록 있음 (계획성 기사)"
else
  echo "  --   C·D등급 경고 블록 없음 → A·B등급이면 정상, C·D등급이면 누락"
fi

echo ""
echo "[1단계 · 사실 표]"
N1=$(awk '/^## 1\./,/^## 2\./' "$F" | grep -c "^| [0-9]")
chk "사실 표 행수" "$N1" 5 8

echo ""
echo "[2단계 · 변화 신호]"
NS=$(grep -c "^### 신호" "$F")
chk "변화 신호 개수" "$NS" 3 5
chk_eq "기사 근거(인용) 개수"  "$(grep -c '기사 근거(인용)' "$F")"   "$NS"
chk_eq "왜 변화 신호인가 개수" "$(grep -c '왜 변화 신호인가' "$F")"  "$NS"
chk_eq "강도 개수"             "$(grep -c '\*\*강도\*\*' "$F")"      "$NS"
chk_eq "지속성 개수"           "$(grep -c '\*\*지속성\*\*' "$F")"    "$NS"

# 신호 간 상호 참조 (최소 2곳)
XREF=$(grep -oE "신호 [0-9](과|와|~|,| 및)" "$F" | wc -l)
chk "신호 상호 참조 흔적" "$XREF" 2 0

echo ""
echo "[3단계 · 영향 분야]"
N3=$(awk '/^## 3\./,/^## 4\./' "$F" | grep -c "^| \*\*")
chk "영향 분야 행수" "$N3" 5 9

echo ""
echo "[4단계 · 미래 예측]"
P=$(awk '/^## 4\./,/^## 5\./' "$F" | grep -cE "^[0-9]+\. ")
R=$(awk '/^## 4\./,/^## 5\./' "$F" | grep -c "(근거: 신호")
chk    "예측 항목 수" "$P" 9 12
chk_eq "예측 항목 = 근거 표기" "$P" "$R"

for y in "1년 후" "3년 후" "5년 후"; do
  grep -q "### $y" "$F" \
    && { printf '  OK   %s 구간 있음\n' "$y"; PASS=$((PASS+1)); } \
    || { printf '  FAIL %s 구간 없음\n' "$y"; FAIL=$((FAIL+1)); }
done

echo ""
echo "[5단계 · 시나리오]"
NSC=$(grep -c "시나리오 —" "$F")
chk_eq "시나리오 개수"      "$NSC" 3
chk_eq "전제 조건 개수"     "$(grep -c '전제 조건' "$F")"     3
chk_eq "발생 가능성 개수"   "$(grep -c '발생 가능성' "$F")"   3
chk_eq "조기경보 지표 개수" "$(grep -c '조기경보 지표' "$F")" 3

echo ""
echo "[6단계 · 미래 기회]"
N6=$(awk '/^## 6\./,/^## 부록/' "$F" | grep -c "^| [0-9]")
chk "기회 아이디어 행수" "$N6" 5 0
for t in "개인" "기업" "정책"; do
  grep -qE "^- \*\*$t\*\*" "$F" \
    && { printf '  OK   대응 제언(%s) 있음\n' "$t"; PASS=$((PASS+1)); } \
    || { printf '  FAIL 대응 제언(%s) 없음\n' "$t"; FAIL=$((FAIL+1)); }
done

echo ""
echo "[부록]"
NA=$(awk '/^## 부록/,0' "$F" | grep -c "^- ")   # 굵게 표기 여부와 무관하게 센다
chk "부록 항목 수" "$NA" 3 0
grep -q "추측으로 채우지 않았습니다" "$F" \
  && { echo "  OK   원자료 확인 안내 문장 있음"; PASS=$((PASS+1)); } \
  || { echo "  FAIL 원자료 확인 안내 문장 없음"; FAIL=$((FAIL+1)); }

echo ""
echo "[정직성 표기]"
NAI=$(grep -o "AI 추론" "$F" | wc -l)
chk "[AI 추론] 표기 횟수" "$NAI" 10 0
grep -q "언급 없음" "$F" \
  && { echo "  OK   '기사에 언급 없음' 표기 있음"; PASS=$((PASS+1)); } \
  || { echo "  FAIL '기사에 언급 없음' 표기 없음"; FAIL=$((FAIL+1)); }

echo ""
echo "[기회 표 · 연결 신호 누락 확인]"
awk '/^## 6\./,/^### 대응/' "$F" | grep "^| [0-9]" \
  | awk -F'|' '{gsub(/^ +| +$/,"",$2); gsub(/^ +| +$/,"",$5);
                printf "  #%-3s 연결 신호: %s\n", $2, ($5==""?"*** 비어 있음 ***":$5)}'

echo ""
echo "=============================================================="
printf " 결과: 통과 %d · 실패 %d\n" "$PASS" "$FAIL"
echo "=============================================================="
echo ""
echo "※ 계수로 검증할 수 없는 항목은 눈으로 확인하세요:"
echo "   - 신호 이름이 기사 제목의 반복이 아닌지 (5패턴 중 하나인지)"
echo "   - 1/3/5년 예측이 반응→누적→구조변화로 층이 다른지"
echo "   - 발생 가능성이 셋 다 같지 않은지"
echo "   - 조기경보 지표가 관측 가능하고 시나리오마다 다른지"
echo "   - 조기경보 중 1개가 '기사 속 수치의 임계 돌파'형인지"
echo "   - 위험 시나리오에 부메랑/악순환 루프가 있는지"
echo "   - 미래 기회에 6가지 유형이 섞였는지"
echo "   - '첫 걸음'이 이번 주에 시작 가능한 크기인지"
echo "   - 기사에 없는 수치·고유명사를 쓰지 않았는지"

[ "$FAIL" -eq 0 ] || exit 1
