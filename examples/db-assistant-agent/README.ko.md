# DB Assistant Agent

[English](README.md) | 한국어

DB Assistant는 Oracle 데이터 딕셔너리에서 조회한 값과 문서에서 읽은 구절을 근거로 질문에 답하는 Flow입니다. 예를 들어 잠금 대기를 조사할 때는 실행 중인 DB에서 관측한 세션 정보와 잠금의 의미를 설명하는 문서의 출처를 따로 다룹니다. 이 예제에는 Flow의 테이블 정의, 문서 지식 전체를 적재하는 SQL, 도구와 모델을 연결하는 Agent Spec이 들어 있습니다.

## 워크플로우

추가 근거가 필요하면 조사 루프가 OCI 모델의 판단 단계로 돌아갑니다. 답변을 작성한 뒤에는 한 번 보정할 수 있습니다. 아래 전체 그래프에서 조기 종료와 기본 분기도 확인할 수 있습니다.

```mermaid
flowchart TD
    prep["요청 준비"] --> step{"다음 조사 단계"}
    step -->|DECIDE| plan["OCI 모델이 조사 계획 수립"]
    plan --> batch{"작업 배정"}
    batch -->|SINGLE| one["작업 1개 실행 후 결과 병합"]
    batch -->|PAIR| two["작업자 2개 병렬 실행 후 결과 병합"]
    one --> batch
    two --> batch
    batch -->|DONE / default| step
    step -->|WRITE| write["답변 작성"]
    write --> check{"답변 검증"}
    check -->|DONE| output["결과 반환"]
    check -->|REPAIR| repair["한 번 보정 후 재검증"]
    repair --> output
```

### Flow가 호출하는 도구

Agent Spec은 도구 호출 노드 13개를 `YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW`의 `plsql_exec` 프로시저 9개에 연결합니다. `decide`는 `LlmNode`를 통해 OCI 모델을 호출합니다. 표의 대시(—)는 해당 방향으로 선언된 포트가 없음을 뜻합니다.

| 프로시저 | 역할 | 호출 노드 | 입력 | 출력 |
|---|---|---|---|---|
| `LOOP_PREPARE` | 조사를 초기화하고 첫 분기를 결정합니다. | `prepare` | `request`, `progress_context` | `decision`, `result` |
| `LOOP_INPUT` | 다음 단계를 결정하고 프롬프트 또는 종료 결과를 반환합니다. | `input` | — | `prompt`, `decision`, `result` |
| `LOOP_PLAN` | 모델 응답을 읽어 조사할 작업을 준비합니다. | `collect` | `response` | — |
| `LOOP_DISPATCH` | 다음 작업 묶음을 정하고 실행할 작업을 반환합니다. | `dispatch` | — | `task1`, `task2`, `decision` |
| `RUN_TASK` | 작업 하나를 실행하고 결과를 반환합니다. | `single`, `db-assistant-worker-1--execute`, `db-assistant-worker-2--execute` | `task` | `result` |
| `LOOP_MERGE_ONE` | 단일 작업의 결과를 병합합니다. | `merge-single` | `result1` | — |
| `LOOP_MERGE` | 병렬로 실행한 두 작업의 결과를 병합합니다. | `merge-pair` | `result1`, `result2` | — |
| `LOOP_WRITE` | 프롬프트로 초안을 작성하거나 답변을 보정합니다. | `write`, `repair` | `prompt` | `response` |
| `LOOP_FINISH` | 응답을 검증해 결과 또는 보정 프롬프트를 반환합니다. | `verify`, `finish` | `response` | `prompt`, `decision`, `result` |

<details>
<summary>전체 제어 흐름 보기 · 부모 Flow와 두 작업자</summary>

화살표는 제어 간선이며 라벨이 없는 화살표의 분기값은 `next`입니다. 각 노드 라벨의 첫 부분은 ID에서 상위 Flow ID와 `--`를 뺀 값입니다.

#### 부모 Flow `db-assistant-v1`

```mermaid
flowchart TD
    n_start(["start"])
    n_prepare["prepare · LOOP_PREPARE"]
    n_initial{"initial"}
    n_initial_stop(["initial-stop"])
    n_initial_error(["initial-error"])
    n_input["input · LOOP_INPUT"]
    n_mode{"mode"}
    n_stop(["stop"])
    n_mode_error(["mode-error"])
    n_decide["decide · OCI LlmNode"]
    n_collect["collect · LOOP_PLAN"]
    n_dispatch["dispatch · LOOP_DISPATCH"]
    n_batch_mode{"batch-mode"}
    n_single["single · RUN_TASK"]
    n_merge_single["merge-single · LOOP_MERGE_ONE"]
    n_parallel["parallel · ParallelFlowNode"]
    n_merge_pair["merge-pair · LOOP_MERGE"]
    n_write["write · LOOP_WRITE"]
    n_verify["verify · LOOP_FINISH"]
    n_verified{"verified"}
    n_done(["done"])
    n_invalid(["invalid"])
    n_repair["repair · LOOP_WRITE"]
    n_finish["finish · LOOP_FINISH"]
    n_repaired(["repaired"])
    n_start --> n_prepare
    n_prepare --> n_initial
    n_initial -->|STOP| n_initial_stop
    n_initial -->|default| n_initial_error
    n_initial -->|READY| n_input
    n_input --> n_mode
    n_mode -->|STOP| n_stop
    n_mode -->|default| n_mode_error
    n_mode -->|DECIDE| n_decide
    n_decide --> n_collect
    n_collect --> n_dispatch
    n_dispatch --> n_batch_mode
    n_batch_mode -->|DONE| n_input
    n_batch_mode -->|default| n_input
    n_batch_mode -->|SINGLE| n_single
    n_single --> n_merge_single
    n_merge_single --> n_dispatch
    n_batch_mode -->|PAIR| n_parallel
    n_parallel --> n_merge_pair
    n_merge_pair --> n_dispatch
    n_mode -->|WRITE| n_write
    n_write --> n_verify
    n_verify --> n_verified
    n_verified -->|DONE| n_done
    n_verified -->|default| n_invalid
    n_verified -->|REPAIR| n_repair
    n_repair --> n_finish
    n_finish --> n_repaired
```

#### 병렬 작업자 `db-assistant-worker-1`

작업자는 `task1`을 `RUN_TASK`의 `task` 포트로 전달하고, 반환된 `result`를 `result1`로 내보냅니다.

```mermaid
flowchart LR
    n_start(["start"])
    n_execute["execute · RUN_TASK"]
    n_end(["end"])
    n_start --> n_execute
    n_execute --> n_end
```

#### 병렬 작업자 `db-assistant-worker-2`

작업자는 `task2`을 `RUN_TASK`의 `task` 포트로 전달하고, 반환된 `result`를 `result2`로 내보냅니다.

```mermaid
flowchart LR
    n_start(["start"])
    n_execute["execute · RUN_TASK"]
    n_end(["end"])
    n_start --> n_execute
    n_execute --> n_end
```

</details>

## 예제 파일

| 폴더 | 내용 |
|---|---|
| [schema/](schema/) | 설치·스냅샷·딕셔너리 테이블 7개, 진행 기록 테이블 2개, 검사 기록 테이블 2개 |
| [knowledge/](knowledge/) | 문서 청크 테이블과 적재 SQL, 고정 커밋에서 SQL을 다시 만드는 유지보수 도구 |
| [spec/agent-spec.json](spec/agent-spec.json) | Agent Spec 26.1.0 Flow. 표시 이름은 `db-assistant-agent`, 그래프 ID는 `db-assistant-v1` |

## SQLcl에서 테이블과 지식 적재하기

Oracle AI Database 26ai의 비어 있는 예제 스키마에 연결하고, 이 README가 있는 디렉터리에서 SQLcl을 시작합니다. 계정에는 해당 스키마에 테이블을 만들 권한과 테이블스페이스 할당량이 필요합니다. 기존 SQL 파일로 적재할 때는 Python 설치나 GitHub 접속이 필요하지 않습니다.

```sql
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
@schema/01_core_tables.sql
@schema/02_progress_tables.sql
@schema/03_inspection_tables.sql
@knowledge/01_snapshot.sql
@knowledge/02_load_chunks.sql
```

세 스키마 스크립트는 최초 한 번 실행합니다. `01_snapshot.sql`은 커밋별 청크 테이블을 만들고 `DBA_SNAPSHOTS`에 스냅샷을 기록합니다. `02_load_chunks.sql`은 주제별 파일 21개를 상대 경로로 호출합니다. 각 행에 원문 경로, 제목, 줄 범위, 출처 URL, 본문과 검색 텍스트를 저장합니다. 적재 도중 SQL 오류가 발생하면 이번 적재 트랜잭션을 롤백합니다. 같은 `BUILDING` 스냅샷에 적재 스크립트를 다시 실행해도 같은 청크 ID는 한 번만 저장됩니다.

배포된 스냅샷의 예상 조회 결과는 문서 192개와 청크 4,430개입니다.

```sql
SELECT COUNT(DISTINCT source_path) AS documents, COUNT(*) AS chunks
FROM DBAC_014CDB29F12DFA6A;

SELECT source_path, line_start, line_end, source_url, body
FROM DBAC_014CDB29F12DFA6A
WHERE source_path = 'db/performance/wait-events.md'
ORDER BY line_start;
```

SQL 적재를 마치면 위 쿼리로 문서 원문을 조회할 수 있습니다. DB Assistant에서 문서 검색을 사용하려면 Hybrid Vector Index를 구성·검증하고 스냅샷을 `READY`로 전환해 `DBA_SETTINGS.active_snapshot`에 연결합니다. 딕셔너리 조회에 사용할 객체 ID, 허용할 뷰와 컬럼, 조회 권한은 대상 DB에서 준비합니다.

## Agent Spec 읽기

최상위 Flow는 노드 25개로 구성됩니다. `request`는 질문 객체를 직렬화한 문자열(예: `{"question":"잠금 대기는 어떻게 확인하나요?"}`)이고, `progress_context`는 기본값이 `"{}"`인 문자열입니다. Flow는 조사 계획을 세우고 단일 또는 병렬 도구의 근거를 병합한 뒤, 최종 응답을 `result` 문자열로 반환합니다.

예제의 스키마 SQL은 테이블을 생성합니다. Flow 등록 전에 대상 도구 스키마에 위 표의 입출력과 일치하는 프로시저 9개를 `DB_ASSISTANT_FLOW` 패키지로 준비하고, 실행 계정에 패키지 실행 권한을 부여합니다. 기존 DB에서 `DBA_FLOW`를 사용한다면 새 이름으로 프로시저를 제공하고 권한과 패키지 의존성을 확인한 뒤 명세를 전환합니다. 의존성에는 딕셔너리 접근을 제한하는 `DBA_GUARD`, 문서 검색·읽기, 진행 기록, 검사 기록 패키지가 있습니다. 명세의 `YOUR_TOOL_SCHEMA`, `YOUR_OCI_MODEL`, `YOUR_OCI_CREDENTIAL`과 `example.invalid` URL을 자신의 환경에 맞게 설정합니다.

## 유지보수자가 지식 SQL 갱신하기

Python 3.9 이상과 표준 라이브러리를 사용합니다. 예제 디렉터리에서 첫 명령은 `oracle/skills`의 지정된 커밋에서 `db/` 문서를 받아 로컬 스냅샷을 만듭니다. 두 번째 명령은 그 파일만 읽어 SQL을 다시 생성합니다.

```sh
python3 knowledge/manage_chunks.py snapshot \
  --commit 014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1 \
  --out /tmp/db-assistant-agent/snapshot.json

python3 knowledge/manage_chunks.py sql \
  --snapshot /tmp/db-assistant-agent/snapshot.json \
  --out knowledge
```

갱신하려면 첫 명령의 커밋 SHA를 바꿉니다. 스냅샷에는 원문과 해시, 청크와 줄 번호, 수집 시각, 원본 라이선스가 담깁니다. 청크 ID는 커밋·경로·줄 범위에서 계산합니다. 같은 스냅샷 파일은 같은 SQL을 생성하며, 같은 커밋을 다시 수집하면 수집 시각이 달라집니다. SQL 파일을 갱신한 뒤 영어·한국어 README에 새 커밋, 문서 수와 청크 수, 테이블 이름을 함께 반영합니다.

## 출처와 라이선스

DB Assistant 예제의 테이블 DDL, Agent Spec, 청크 관리 도구는 UPL 1.0으로 배포합니다. [UPL 1.0 전문](https://oss.oracle.com/licenses/upl/)

Copyright (c) 2026 Oracle and/or its affiliates.

문서 지식은 `oracle/skills` 커밋 `014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1`의 `db/`에서 가져왔습니다. 원본의 2025년 저작권 고지와 UPL 1.0 전문은 스냅샷 SQL에도 들어 있습니다. [원본 문서](https://github.com/oracle/skills/tree/014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1/db) · [원본 라이선스](https://github.com/oracle/skills/blob/014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1/LICENSE.txt)
