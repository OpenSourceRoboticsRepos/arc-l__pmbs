#!/usr/bin/env bash
# Headless PMBS vs. serial MCTS benchmark on the paper's "hard" test cases.
#   DEMO_CASES   space-separated case numbers of test-cases/hard (default "01"; "all" = 01..20)
#   DEMO_TIME    planning budget per action in seconds (default 30, as in mcts_run.sh)
#   DEMO_TRIALS  trials per case (--max_test_trials; default 1, the scripts default to 5)
#   DEMO_ENVS    number of Isaac Gym environments for PMBS (default 500, as in mcts_parallel_run.sh)
#   DEMO_METHODS comma-separated: serial,parallel (default both)
#   DEMO_OUT     output directory (default: a fresh temporary directory)
set -u
cd "$(dirname "$0")/.."
CASES=${DEMO_CASES:-01}
[ "$CASES" = "all" ] && CASES=$(seq -w 1 20 | tr '\n' ' ')
TIME=${DEMO_TIME:-30}
ENVS=${DEMO_ENVS:-500}
TRIALS=${DEMO_TRIALS:-1}
METHODS=${DEMO_METHODS:-serial,parallel}
OUT=${DEMO_OUT:-$(mktemp -d)}
mkdir -p "$OUT"
echo "[demo] cases: $CASES | time budget: ${TIME}s | trials/case: $TRIALS | PMBS envs: $ENVS | methods: $METHODS | out: $OUT"

run_method() {  # $1 = serial|parallel
    local method=$1 script envs
    if [ "$method" = serial ]; then script=mcts_main.py; envs=2; else script=mcts_main_parallel_new.py; envs=$ENVS; fi
    rm -rf logs_mcts && mkdir -p "$OUT/$method" && ln -sfn "$OUT/$method" logs_mcts
    for c in $CASES; do
        echo "[demo] $method: case hard/test$c.txt"
        python "$script" --test_case "test-cases/hard/test$c.txt" --time_limit "$TIME" --num_envs "$envs" --max_test_trials "$TRIALS" --headless \
            > "$OUT/$method-test$c.log" 2>&1
        echo "[demo] $method: case $c exit $? ($(grep -c . "$OUT/$method-test$c.log") log lines)"
    done
    rm -f logs_mcts
    echo "[demo] ===== evaluate.py ($method) ====="
    python docker/evaluate_ndmin.py --log "$OUT/$method" | tail -6 | tee "$OUT/$method-summary.txt"
}

status=0
for m in ${METHODS//,/ }; do
    run_method "$m"
    grep -q "^completion" "$OUT/$m-summary.txt" || status=1
done
if [ $status -eq 0 ]; then echo "[demo] RESULT: PASS"; else echo "[demo] RESULT: FAIL"; fi
exit $status
