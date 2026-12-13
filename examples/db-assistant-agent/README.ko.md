# DB Assistant Agent

[English](README.md) | 한국어

DB Assistant는 Oracle 데이터 딕셔너리에서 조회한 값과 문서에서 읽은 구절을 근거로 질문에 답하는 Flow입니다. 예를 들어 잠금 대기를 조사할 때는 실행 중인 DB에서 관측한 세션 정보와 잠금의 의미를 설명하는 문서의 출처를 따로 다룹니다. 이 예제에는 Flow의 테이블 정의, 문서 지식 전체를 적재하는 SQL, 도구와 모델을 연결하는 Agent Spec이 들어 있습니다.

## Top SQL로 업무 화면 지연 조사하기 · 데모

[![1분 동안 경과 시간이 가장 많이 늘어난 SQL 5개와 각각의 실행 횟수.](demo/top-sql.ko.png)](demo/top-sql.ko.mp4)

실행 계정이 SQLcl에서 질문을 입력하고 저장 Agent `DB_ASSISTANT_V1`을 직접 호출합니다. `PRINT outputs`로 승인 요청을 확인하고, DBA가 요청을 하나씩 승인할 때마다 다시 측정합니다. 후속 질문은 직전 측정값을 인용합니다. 영상에는 응답을 발췌하고 SQL ID를 A–E로 표시했습니다. [35초 무음 MP4 재생](demo/top-sql.ko.mp4) · [SQLcl로 따라 하기](#기존-agent로-업무-화면-지연-조사하기) · [장면 소스와 검증값](demo/sqlcl-replay/REHEARSAL.md)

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
| `RUN_TASK` | 1분 Top SQL 측정 등 조사 작업 하나를 실행하고 결과를 반환합니다. | `single`, `db-assistant-worker-1--execute`, `db-assistant-worker-2--execute` | `task` | `result` |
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
| [schema/](schema/) | 설치·스냅샷·딕셔너리·진행·검사 테이블, 컬럼 승인 요청 테이블과 검토 프로시저 |
| [run/](run/) | 컬럼 승인, `RUN_TASK`용 잠금 조회·Top SQL 측정 도구, SQLcl 등록·실행 예제 |
| [knowledge/](knowledge/) | 문서 청크 테이블과 적재 SQL, 고정 커밋에서 SQL을 다시 만드는 유지보수 도구 |
| [spec/agent-spec.json](spec/agent-spec.json) | Agent Spec 26.1.0 Flow. 표시 이름은 `db-assistant-agent`, 그래프 ID는 `db-assistant-v1` |

## 설치 계정과 실행 계정의 권한

대상 PDB에서 계정 두 개를 사용합니다. Agent Spec과 SQL의 `YOUR_TOOL_SCHEMA`에는 테이블과 도구 패키지의 소유자를, SQL의 `APP_USER`에는 Flow를 호출할 계정명을 넣습니다.

| 계정 | 작업 | 필요한 권한 |
|---|---|---|
| `YOUR_TOOL_SCHEMA` (설치 계정) | 자기 스키마에 테이블 생성 및 문서 적재 | `CREATE SESSION`, `CREATE TABLE`, 대상 테이블스페이스 할당량 |
| `YOUR_TOOL_SCHEMA` (패키지 소유자) | 별도로 준비한 `DB_ASSISTANT_FLOW` 패키지 설치 | `CREATE PROCEDURE`와 컴파일 시 구현에서 참조하는 외부 객체에 대해 직접 부여받은 권한 |
| `APP_USER` (실행 계정) | DB 접속, Flow 실행 및 도구 호출 | `CREATE SESSION`, `DBMS_AI_AGENT`와 `YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW` 각각에 대한 `EXECUTE`. 예제의 OCI 모델을 호출하려면 이 계정이 명세에 지정한 DB 자격 증명을 사용할 수 있어야 하며, 네트워크 ACL에서 모델 엔드포인트로의 접속을 허용해야 합니다. |

패키지를 설치한 뒤 소유자가 실행 계정에 호출 권한을 부여합니다. [Oracle PL/SQL 도구 실행 요건](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/agent-building-blocks/define-tools-and-built-in-tool-types.html) · [모델 자격 증명과 네트워크 접근](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/agent-building-blocks/llm-configuration-and-access.html)

```sql
GRANT EXECUTE ON YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW TO APP_USER;
```

### 데이터 딕셔너리 조회 권한

도구에 허용할 뷰의 객체 ID는 `DBA_DICT_OBJECTS`에, 허용할 컬럼은 `DBA_DICT_COLUMNS`에 등록합니다. 이 두 테이블은 도구의 조회 범위를 정합니다. Oracle은 실제 조회를 수행하는 계정의 권한도 확인합니다.

예를 들어 잠금 조사에 `V$SESSION`을 허용하고 조회 패키지가 `AUTHID CURRENT_USER`로 `APP_USER`의 권한을 사용한다면, 해당 SYS 뷰의 권한을 부여할 수 있는 관리자가 대상 PDB에서 다음 문장을 실행합니다.

```sql
GRANT SELECT ON SYS.V_$SESSION TO APP_USER;
```

필요한 뷰마다 `SELECT`를 직접 부여합니다. 운영상 더 넓은 카탈로그 조회가 필요한 호출자에 한해 `SELECT_CATALOG_ROLE`을 고려합니다. 실제 조회 패키지가 `AUTHID DEFINER`이면 해당 패키지의 소유자에게 뷰 조회 권한을 직접 부여합니다. 어떤 권한 모델을 쓰는지는 배포한 패키지 선언에서 확인합니다. [Oracle 카탈로그 권한](https://docs.oracle.com/en/database/oracle/oracle-database/26/dbseg/managing-system-privileges.html) · [호출자 권한과 정의자 권한](https://docs.oracle.com/en/database/oracle/oracle-database/26/lnpls/invokers-rights-and-definers-rights-authid-property.html)

위 호출자 권한 예시에서는 `APP_USER`로 접속해 다음 쿼리를 실행합니다.

```sql
SELECT sid FROM v$session WHERE 1=0;
```

오류 없이 0행이 반환되면 이 세션에서 해당 뷰를 SQL로 직접 조회할 수 있습니다. 패키지와 Flow를 배포한 뒤에는 같은 계정으로 현재 잠금 대기 상황을 질문하고, 도구가 허용된 뷰를 조회하는지 확인합니다.

## SQLcl에서 테이블과 지식 적재하기

이 README가 있는 디렉터리에서 SQLcl을 시작하고, Oracle AI Database 26ai의 비어 있는 예제 스키마에 설치 계정 `YOUR_TOOL_SCHEMA`로 접속합니다. 기존 SQL 파일로 적재할 때는 Python 설치나 GitHub 접속이 필요하지 않습니다.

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

SQL 적재를 마치면 위 쿼리로 문서 원문을 조회할 수 있습니다. DB Assistant에서 문서 검색을 사용하려면 Hybrid Vector Index를 구성·검증하고 스냅샷을 `READY`로 전환해 `DBA_SETTINGS.active_snapshot`에 연결합니다.

## Agent Spec 읽기

최상위 Flow는 노드 25개로 구성됩니다. `request`는 질문 객체를 직렬화한 문자열(예: `{"question":"잠금 대기는 어떻게 확인하나요?"}`)이고, `progress_context`는 기본값이 `"{}"`인 문자열입니다. Flow는 조사 계획을 세우고 단일 또는 병렬 도구의 근거를 병합한 뒤, 최종 응답을 `result` 문자열로 반환합니다.

Flow 등록 전에 위 도구 표의 입출력과 일치하는 프로시저 9개를 `YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW` 패키지에 구현합니다. 기존 DB에서 `DBA_FLOW`를 사용한다면 새 이름으로 프로시저를 제공하고 권한과 패키지 의존성을 확인한 뒤 명세를 전환합니다. 의존성에는 딕셔너리 접근을 제한하는 `DBA_GUARD`, 문서 검색·읽기, 진행 기록, 검사 기록 패키지가 있습니다. 명세의 `YOUR_TOOL_SCHEMA`, `YOUR_OCI_MODEL`, `YOUR_OCI_CREDENTIAL`과 `example.invalid` URL을 자신의 환경에 맞게 설정합니다.

## 딕셔너리 컬럼 승인하기

도구 스키마 소유자로 SQLcl에서 다음 스크립트를 실행합니다. 기존에 스키마 스크립트 3개를 적용했다면 `04_dictionary_requests.sql`부터 진행합니다. 승인자는 대상 PDB의 `ALL_OBJECTS`와 `ALL_TAB_COLUMNS`에서 요청된 SYS 뷰와 컬럼을 확인할 수 있어야 합니다.

```sql
@schema/04_dictionary_requests.sql
@run/install_lock_task.sql
@run/propose_lock_columns.sql
```

마지막 스크립트는 잠금 조사에 필요한 `V$SESSION` 컬럼 6개를 제안합니다. 각 행의 출처와 요청 사유를 검토한 뒤 승인할 컬럼마다 아래 블록을 실행합니다. 거절할 때는 `REJECTED`와 거절 사유를 입력합니다. 승인 프로시저는 처리자와 결정을 기록하고, 대상 DB의 객체 ID·컬럼 순번·자료형을 읽어 등록합니다. `V$SESSION`과 `V_$SESSION` 두 이름을 모두 별칭으로 등록합니다. 뷰를 읽을 Oracle 권한은 별도로 부여합니다.

```sql
SELECT request_id, object_name, column_name, reason, source_ref
FROM DBA_DICT_REQUESTS WHERE status = 'PENDING' ORDER BY request_id;

SET DEFINE ON
ACCEPT review_id NUMBER PROMPT 'Request ID: '
EXEC DBA_DICT_REVIEW(&review_id, 'APPROVED', 'Reviewed source and column')
COMMIT;
UNDEFINE review_id
```

소유자는 실행 계정에 요청 프로시저와 잠금 예제 도구의 호출 권한을 부여합니다. 승인 프로시저와 허용 목록 쓰기 권한은 소유자가 관리합니다.

```sql
GRANT EXECUTE ON DBA_DICT_REQUEST TO APP_USER;
GRANT EXECUTE ON DBA_DICT_LOCK_TASK TO APP_USER;
```

### RUN_TASK에 승인 절차 연결하기

조사 단계가 선택할 수 있는 작업에 `lock_wait_classes`를 추가합니다. 문서 도구가 `V$SESSION.WAIT_CLASS`를 확인할 수 있는 구절을 읽으면 해당 출처 URL을 작업 입력에 담습니다. 예제 스냅샷에서는 청크 `d51c4938570c481c7f5b28c5`가 한 예입니다. `RUN_TASK`의 해당 분기에서 도구 입력과 출력을 지역 CLOB 변수로 받습니다.

```sql
SELECT JSON_OBJECT('source_ref' VALUE passage_source_url RETURNING CLOB)
INTO lock_input FROM dual;
DBA_DICT_LOCK_TASK(lock_input, lock_result);
```

병합 프로시저가 기대하는 형식으로 `lock_result`를 반환합니다. 검증에 사용한 구현은 작업의 `request_id`, `batch_id`, `action_id`를 응답에 복사했습니다. 조회에 성공하면 `data`에 결과 행을 담고, 승인 대기이면 `error`에 도구의 승인 응답 전체를 담아 답변 작성 단계까지 컬럼명과 승인 요청 번호를 전달했습니다. 작업의 `request_id`는 Flow 실행 번호이고, `requests[].request_id`는 각 컬럼의 승인 요청 번호입니다.

예제 도구는 SELECT 목록과 필터에서 사용하는 모든 컬럼의 등록 상태를 확인하고, 호출자 권한으로 고정된 조회문을 실행합니다. 다른 딕셔너리 조회에도 SQL 검사기가 식별한 뷰·컬럼마다 `DBA_DICT_REQUEST(view, column, reason, source_ref, request_id, status, object_id, decision_note)`를 호출할 수 있습니다. 모두 `REGISTERED`이고 실제 객체 ID까지 일치하면 기존 SQL 검사 절차를 거쳐 조회합니다. [요청·승인 프로시저](schema/04_dictionary_requests.sql) · [잠금 조회 구현](run/install_lock_task.sql)

- **미등록 컬럼.** 도구는 `PARTIAL`과 문서 출처, 누락된 컬럼별 요청 번호를 반환합니다. 병합·답변 작성 단계에서 이 번호와 문서 근거를 유지하고 아직 확인하지 못한 DB 관측값을 표시합니다. 병렬 작업자가 같은 컬럼을 요청하면 동일한 번호를 받습니다.
- **승인 후 재질의.** 같은 질문을 다시 실행하면 승인된 컬럼으로 조회합니다. 거절된 컬럼은 기존 번호, `REJECTED`, 거절 사유를 반환합니다. 뷰나 컬럼이 없거나 승인자에게 보이지 않으면 승인이 실패합니다. 실제 조회 권한이 부족하면 `ACCESS_UNAVAILABLE`, 조회에 성공했지만 현재 enqueue 잠금 대기가 없으면 `SUCCEEDED`와 빈 `rows` 배열을 반환합니다.

## DB Assistant 등록 및 실행

전체 Flow를 실행하기 전에 도구 패키지에 승인 분기를 연결하고 문서 검색과 OCI 호출을 구성합니다. 예제 디렉터리에서 `spec/agent-spec.json`을 로컬 작업 파일로 복사합니다. 복사본에서 모든 `YOUR_TOOL_SCHEMA`, 엔드포인트 URL, `YOUR_OCI_MODEL`, `YOUR_OCI_CREDENTIAL`을 배포 값으로 바꿉니다. 자격 증명은 DB에 저장한 이름을 사용합니다.

환경값을 적용한 JSON으로 SQLcl 바인드 파일을 생성합니다. jq가 전체 명세를 짧은 SQL 문자열로 나누고, SQLcl이 이를 임시 CLOB으로 조립합니다.

```sh
jq -j -f run/bind_spec.jq configured-spec.json > bind_spec.sql
```

jq가 성공하면 `APP_USER`로 접속해 같은 SQLcl 세션에서 다음을 실행합니다. 등록 스크립트는 `DBMS_AI_AGENT.CREATE_AGENT`를 한 번 호출하고 `SYS.USER_AI_AGENTS`에서 저장명 `DB_ASSISTANT_AGENT`를 확인합니다. 이미 사용 중인 이름이면 등록·실행 스크립트 양쪽에 같은 새 이름을 지정합니다. [등록 SQL](run/create_agent.sql) · [Oracle CREATE_AGENT](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/create-and-manage-agents/create-an-agent.html)

```sql
@bind_spec.sql
@run/create_agent.sql
@run/execute_agent.sql
```

실행 스크립트는 저장명을 지정해 `DBMS_AI_AGENT.EXECUTE_AGENT`로 “현재 잠금에 막힌 세션의 대기 클래스는 무엇인가요?”라고 묻습니다. `request` 입력에는 질문 객체를 직렬화한 문자열을 전달하고 반환 CLOB에서 Flow의 `result`를 출력합니다. 기본 6개 컬럼만 승인된 상태에서 `WAIT_CLASS`를 조회하면 승인 요청 번호가 나옵니다. 소유자가 승인하고 실행 계정의 뷰 조회 권한이 준비되면 `APP_USER`에서 **`@run/execute_agent.sql`만 다시 실행**합니다. [실행 SQL](run/execute_agent.sql)

### Oracle AI Database 23.26.4.1.0 검증 결과

[잠금 대기 예제의 컬럼 승인 영상 보기 (30초 MP4)](demo/column-approval.ko.mp4)

2026년 12월 12일, 실행 계정에서 예제의 전체 Flow를 `CREATE_AGENT`로 등록하고 저장된 이름으로 `EXECUTE_AGENT`를 호출했습니다. OCI Generative AI와 활성 문서 스냅샷 4,430개 청크를 사용했고, 임시 어댑터로 배포 환경의 업무 프로시저 9개를 연결했습니다. 도구 스키마 소유자에게 대상 뷰의 컬럼 메타데이터가 보이지 않아, DBA가 승인 프로시저의 SQL을 익명 블록으로 실행해 별도 테스트 목록에 승인했습니다.

| 질문 또는 조건 | 확인한 결과 |
| --- | --- |
| 현재 DB 버전과 대기 클래스의 의미 | Flow가 딕셔너리 조회 결과 `23.26.4.1.0`과 `db/performance/wait-events.md` 3–24행을 인용했습니다. 직접 SQL로 버전과 인용된 청크를 대조했습니다. |
| 기본 6개 컬럼만 승인한 상태에서 잠금 질문 | `PARTIAL`. 답변에 `WAIT_CLASS`와 대기 중인 승인 요청 번호가 표시됐습니다. 승인 테이블에 저장된 출처는 Flow가 실제로 읽은 구절과 일치했습니다. |
| `WAIT_CLASS` 승인 후 같은 질문 | 같은 저장 Agent가 `SUCCEEDED`를 반환했습니다. 결과 0행은 같은 시점의 enqueue 잠금 대기 직접 조회와 일치했습니다. |
| 테스트 테이블의 행 잠금을 한 세션이 기다리는 동안 같은 질문 | `SUCCEEDED`와 대기 클래스 `Application` 1행을 반환했습니다. 실행 직전·직후에 직접 조회한 세션과 대기 클래스가 모두 일치했습니다. |

별도 DB 검증에서는 같은 컬럼을 동시에 요청한 호출자들이 동일한 요청 번호를 받았고, 뷰 조회 권한이 없는 호출자는 `ACCESS_UNAVAILABLE`을 받았습니다.

## 기존 Agent로 업무 화면 지연 조사하기

**“업무 화면이 평소보다 느립니다. 지금부터 1분 동안 DB 처리 시간이 가장 많이 늘어난 SQL 5개와 각각의 실행 횟수를 알려주세요.”** 기존 조사 단계가 `top_sql_60s`를 선택하고 `RUN_TASK`에서 단일 작업으로 실행합니다. 승인 후 재질의와 후속 질문도 같은 저장 Agent를 사용합니다.

### 측정 도구 연결

예제 디렉터리에서 SQLcl을 시작합니다. 도구 소유자가 공통 승인 스키마와 측정 도구를 설치하고 **현재 저장 Agent가 실제로 호출하는 패키지**에 연결합니다. 먼저 기존 패키지 본문을 백업합니다. 실제 패키지명이 다르면 아래 `DB_ASSISTANT_FLOW`를 해당 이름으로 바꿉니다. 연결 스크립트는 조사 패키지의 계획·배정·실행·근거 처리 코드를 확인합니다. 구조가 다른 버전이면 DDL 실행 전에 중단하고 확인할 위치를 표시합니다. 배포 패키지를 다시 빌드할 때도 이 변경을 원본에 반영합니다.

```sql
@schema/04_dictionary_requests.sql
@run/install_top_sql_task.sql
@run/connect_top_sql.sql DB_ASSISTANT_FLOW
GRANT EXECUTE ON DBA_DICT_REQUEST TO APP_USER;
GRANT EXECUTE ON DBA_TOP_SQL_TASK TO APP_USER;
```

DBA가 실행 계정에 `SELECT ON SYS.V_$SQLSTATS`를 부여합니다. 승인자는 `ALL_OBJECTS`와 `ALL_TAB_COLUMNS`에서 뷰와 컬럼을 확인할 수 있어야 합니다. 기존 승인 절차로 `SQL_ID`(두 시점의 SQL 매칭), `ELAPSED_TIME`(순위 산정), `EXECUTIONS`(실행 횟수)를 검토합니다. 빈 허용 목록에서는 세 컬럼을 모두 요청합니다. 영상은 `SQL_ID`를 승인한 시점부터 시작합니다. 미승인 컬럼은 한 응답에 표시되고 각각의 요청 번호와 사유가 붙습니다. 목록 승인과 함께 실제 뷰 조회 권한도 필요합니다. [승인 프로시저](schema/04_dictionary_requests.sql) · [Oracle V$SQLSTATS](https://docs.oracle.com/en/database/oracle/oracle-database/26/refrn/V-SQLSTATS.html)

### 최초 질문과 후속 질문 실행

대상 PDB의 실행 계정으로 SQLcl 세션을 열고 저장된 이름을 조회합니다. 아래 두 번의 호출에는 검증에 사용한 `DB_ASSISTANT_V1`을 적었습니다. 등록 예제의 기본 이름은 `DB_ASSISTANT_AGENT`입니다. 자신의 조회 결과에 맞춰 두 호출의 이름을 지정하세요.

```sql
SELECT agent_name FROM SYS.USER_AI_AGENTS;
SET DEFINE OFF
SET LONG 1000000
SET LONGCHUNKSIZE 32767
VARIABLE question VARCHAR2(4000)
VARIABLE request_id VARCHAR2(32)
VARIABLE inputs CLOB
VARIABLE outputs CLOB
VARIABLE traces CLOB
```

**1. 1분간 Top SQL 측정.** 질문을 `request.question`에 넣고, 요청 ID를 `progress_context`에 넣습니다. 두 입력 포트의 `value`는 각각 직렬화한 JSON 문자열입니다. 측정 도구에는 65초를 초과하는 실행 예산이 필요합니다.

```sql
EXEC :question := '업무 화면이 느립니다. 지금부터 1분간 경과 시간이 가장 많이 늘어난 SQL 5개와 각각의 실행 횟수를 알려주세요.';
DECLARE
    request_text VARCHAR2(4000);
    progress_text VARCHAR2(4000);
BEGIN
    :request_id := LOWER(RAWTOHEX(SYS_GUID()));
    SELECT JSON_OBJECT('question' VALUE :question),
           JSON_OBJECT('request_id' VALUE :request_id, 'enabled' VALUE 'false' FORMAT JSON)
    INTO request_text, progress_text FROM dual;
    SELECT JSON_ARRAY(
        JSON_OBJECT('name' VALUE 'request', 'value' VALUE request_text),
        JSON_OBJECT('name' VALUE 'progress_context', 'value' VALUE progress_text)
        RETURNING CLOB)
    INTO :inputs FROM dual;
END;
/
EXEC :outputs := DBMS_AI_AGENT.EXECUTE_AGENT(agent_name => 'DB_ASSISTANT_V1', inputs => :inputs, traces => :traces);
PRINT outputs
```

함수 반환값은 `:outputs`에 저장됩니다. `PRINT outputs`는 응답 전체를 출력하고 아래 쿼리는 안쪽의 `result`를 펼쳐 보여 줍니다. `PARTIAL`이면 DBA가 별도 세션에서 표시된 요청 번호를 검토·승인하고 커밋합니다. 실행 계정은 1단계 전체를 다시 실행해 새 요청 ID를 발급합니다. `SUCCEEDED`와 측정 행을 확인하면 같은 세션에서 2단계로 진행하세요.

```sql
SELECT JSON_VALUE(:outputs, '$.result' RETURNING CLOB) AS result FROM dual;
```

**2. 같은 Agent에 1위의 이유 묻기.** 대상 ID에는 애플리케이션에서 사용하는 `conversation_context.target_id`를 입력하세요. 직전 응답의 `executed_queries`에서 성공한 측정과 UTC 종료 시각을 가져와 후속 질문과 함께 전달합니다. 답변에서는 `sources`의 `origin = HISTORY`와 `tool_calls = 0`을 확인하세요.

```sql
VARIABLE target_id VARCHAR2(128)
EXEC :target_id := 'YOUR_CONVERSATION_TARGET_ID';
EXEC :question := '방금 측정에서 1위 SQL은 자주 실행됐나요, 한 번에 오래 걸렸나요? 다른 SQL과 비교해 주세요.';
DECLARE
    result_text CLOB;
    prior_result JSON_OBJECT_T;
    queries JSON_ARRAY_T;
    evidence JSON_OBJECT_T;
    measurement JSON_OBJECT_T;
    matches JSON_ARRAY_T := JSON_ARRAY_T();
    turn JSON_OBJECT_T := JSON_OBJECT_T();
    turns JSON_ARRAY_T := JSON_ARRAY_T();
    ctx JSON_OBJECT_T := JSON_OBJECT_T();
    request_doc JSON_OBJECT_T := JSON_OBJECT_T();
    request_text CLOB;
BEGIN
    SELECT JSON_VALUE(:outputs, '$.result' RETURNING CLOB ERROR ON ERROR ERROR ON EMPTY)
    INTO result_text FROM dual;
    prior_result := JSON_OBJECT_T.parse(result_text);
    queries := prior_result.get_array('executed_queries');
    IF prior_result.get_string('status') <> 'SUCCEEDED' OR queries IS NULL THEN
        RAISE_APPLICATION_ERROR(-20115, 'Run the approved measurement first');
    END IF;
    FOR i IN 0..queries.get_size()-1 LOOP
        evidence := TREAT(queries.get(i) AS JSON_OBJECT_T);
        IF evidence.get_string('tool') = 'top_sql_60s' AND evidence.get_string('status') = 'SUCCEEDED' THEN
            matches.append(evidence);
            measurement := evidence.get_object('data');
        END IF;
    END LOOP;
    IF matches.get_size() <> 1 OR measurement IS NULL OR NVL(measurement.get_number('row_count'), 0) < 1 THEN
        RAISE_APPLICATION_ERROR(-20115, 'The previous measurement has no ranked rows');
    END IF;
    turn.put('observed_at', measurement.get_string('ended_at'));
    turn.put('request_id', :request_id);
    turn.put('executed_queries', matches);
    turns.append(turn);
    ctx.put('target_id', :target_id);
    ctx.put('turns', turns);
    request_doc.put('conversation_context', ctx);
    request_doc.put('question', :question);
    request_text := request_doc.to_clob();
    SELECT JSON_ARRAY(JSON_OBJECT('name' VALUE 'request', 'value' VALUE request_text RETURNING CLOB)
                      RETURNING CLOB) INTO :inputs FROM dual;
END;
/
EXEC :outputs := DBMS_AI_AGENT.EXECUTE_AGENT(agent_name => 'DB_ASSISTANT_V1', inputs => :inputs, traces => :traces);
PRINT outputs
```

같은 작업을 스크립트로 실행할 수도 있습니다. [측정 스크립트](run/execute_top_sql.sql) · [후속 질문 스크립트](run/explain_top_sql.sql)

도구는 호출자 권한으로 현재 인스턴스에서 통계를 60초 간격으로 두 번 읽습니다. 두 시점에 모두 있는 SQL ID를 대상으로 카운터가 감소하거나 경과 시간 증가량이 0인 항목을 제외합니다. 경과 시간 증가량 내림차순, 동률이면 SQL ID 순으로 정렬해 UTC 측정 시각과 최대 5행을 반환합니다. 진행 중인 실행의 횟수 증가분은 0일 수 있습니다. 건당 경과 시간은 실행 횟수 증가분이 양수일 때만 계산하는 구간 참고값입니다. 병렬 실행에서는 작업자들의 시간이 누적될 수 있습니다. [측정 도구](run/install_top_sql_task.sql) · [Oracle 컬럼 정의](https://docs.oracle.com/en/database/oracle/oracle-database/26/refrn/V-SQLSTATS.html)

### 검증에서 받은 답변

2026년 12월 13일 Oracle AI Database 23.26.4.1.0에서 별도 승인 목록에 `SQL_ID`만 승인한 상태로 시작했습니다. 같은 저장 Agent가 `PARTIAL`과 함께 `ELAPSED_TIME` **21번**, `EXECUTIONS` **22번**을 반환했습니다. 21번만 승인하고 다시 묻자 22번만 남았습니다. 두 요청을 승인한 뒤 **05:32:04.898–05:33:05.766 UTC** 구간에서 5행을 받았습니다. 두 스냅샷을 독립 SQL로 대조해 다섯 행의 순위, 경과 시간 증가량, 실행 횟수 증가량이 모두 일치하는 것을 확인했습니다.

| SQL 별칭 | 경과 시간 증가량(초) | 실행 횟수 증가량 |
| --- | ---: | ---: |
| SQL A | 25.762071 | 1,640 |
| SQL B | 4.628897 | 145,439 |
| SQL C | 3.716050 | 205 |
| SQL D | 3.692368 | 204 |
| SQL E | 3.677945 | 206 |

후속 질문에서 Agent는 도구 호출 0회로 직전 측정값을 인용했습니다. SQL B가 A보다 약 89배 자주 실행됐지만, 건당 경과 시간의 구간 추정치는 A가 약 15.71ms, B가 약 0.032ms였습니다. A가 더 많은 경과 시간을 누적한 이유를 보여 줍니다. 실제로 해당 화면이 A를 호출했는지는 애플리케이션 기록과 대조해야 합니다.

한국어 직접 호출 예제를 별도로 검증했습니다. 2026년 12월 13일 승인된 실행 계정에서 08:39:25.994–08:40:26.733 UTC의 5행을 받았습니다. 첫 응답은 `SUCCEEDED`와 도구 호출 1회, 후속 응답은 `SUCCEEDED`, `HISTORY`, 도구 호출 0회였습니다. 잠금 대기 질문의 별도 검증에서도 실행에 성공했고, 당시 대기 세션은 0개였습니다.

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
