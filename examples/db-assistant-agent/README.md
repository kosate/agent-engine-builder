# DB Assistant Agent

DB Assistant는 Oracle 데이터 딕셔너리에서 조회한 값과 문서에서 읽은 구절을 근거로 질문에 답하는 Flow입니다. 예를 들어 잠금 대기를 조사할 때는 실행 중인 DB에서 관측한 세션 정보와 잠금의 의미를 설명하는 문서의 출처를 따로 다룹니다. 이 예제에는 Flow의 테이블 정의, 문서 지식 전체를 적재하는 SQL, 도구와 모델을 연결하는 Agent Spec이 들어 있습니다.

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

SQL 적재는 원문 보관까지 수행합니다. 원본 Agent가 지식을 검색하려면 Hybrid Vector Index를 구성·검증하고 스냅샷을 `READY`로 전환해 `DBA_SETTINGS.active_snapshot`에 연결해야 합니다. 예제의 딕셔너리 테이블에는 구조만 있습니다. 실제 객체 ID, 허용할 뷰와 컬럼, 조회 권한은 대상 DB에서 준비합니다.

## Agent Spec 읽기

최상위 Flow는 노드 25개로 구성됩니다. `request`는 질문 객체를 직렬화한 문자열(예: `{"question":"잠금 대기는 어떻게 확인하나요?"}`)이고, `progress_context`는 기본값이 `"{}"`인 문자열입니다. Flow는 조사 계획을 세우고 단일 또는 병렬 도구의 근거를 병합한 뒤, 최종 응답을 `result` 문자열로 반환합니다.

실제 등록·호출은 해당 DB의 실행 환경에서 별도로 구성합니다. 명세는 `DBA_FLOW`의 서로 다른 프로시저 9개에 연결됩니다. 이 패키지와 딕셔너리 조회를 제한하는 `DBA_GUARD`, 문서 검색·읽기 패키지, 진행·검사 기록 패키지 등 원본 런타임의 의존성이 필요합니다. 명세의 `YOUR_TOOL_SCHEMA`, `YOUR_OCI_MODEL`, `YOUR_OCI_CREDENTIAL`과 `example.invalid` URL을 자신의 환경에 맞게 설정합니다.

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

갱신하려면 첫 명령의 커밋 SHA를 바꿉니다. 스냅샷에는 원문과 해시, 청크와 줄 번호, 수집 시각, upstream 라이선스가 담깁니다. 청크 ID는 커밋·경로·줄 범위에서 계산합니다. 같은 스냅샷 파일은 같은 SQL을 생성하며, 같은 커밋을 다시 수집하면 수집 시각이 달라집니다. SQL 파일을 갱신한 뒤 문서 수와 청크 수, 새 커밋에 대응하는 테이블 이름을 이 README에 반영합니다.

## 출처와 라이선스

테이블 DDL, Flow와 청크 분할 방식은 `nl2sql-agent/agents/db-assistant`의 자료를 사용합니다. 원본 프로젝트에는 다음 저작권 고지와 UPL 1.0이 적용됩니다. [프로젝트 라이선스](../../LICENSE.txt)

Copyright (c) 2026 Oracle and/or its affiliates.

문서 지식은 `oracle/skills` 커밋 `014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1`의 `db/`에서 가져왔습니다. 원본의 2025년 저작권 고지와 UPL 1.0 전문은 스냅샷 SQL에도 들어 있습니다. [원본 문서](https://github.com/oracle/skills/tree/014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1/db) · [원본 라이선스](https://github.com/oracle/skills/blob/014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1/LICENSE.txt)
