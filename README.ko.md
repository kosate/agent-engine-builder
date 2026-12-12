# Agent Engine Builder

[English](README.md) | 한국어

Oracle AI Database Agent Engine용 Agent와 Flow의 명세(Agent Spec JSON)를 설계하고 검토하는 커뮤니티 스킬입니다. 명세를 생성하고 `DBMS_AI_AGENT`로 실행하는 SQL을 작성할 수 있습니다. 포함된 명세는 Agent Spec 26.1.0을 대상으로 합니다.

## 스킬 설치

저장소를 복제한 뒤, 저장소 루트에서 아래 명령으로 Codex 사용자 스킬 디렉터리에 처음 설치할 수 있습니다.

```sh
mkdir -p ~/.codex/skills
test ! -e ~/.codex/skills/agent-engine-builder && cp -R skills/agent-engine-builder ~/.codex/skills/
```

새 Codex 세션에서 `$agent-engine-builder`를 호출합니다. 설치 폴더에는 스킬 지침과 참조 문서, 라이선스가 함께 들어 있습니다. [스킬 지침](skills/agent-engine-builder/SKILL.md)

## 예제

- **DB Assistant**는 Oracle 데이터 딕셔너리와 문서 지식을 활용하는 Flow입니다. 예제에서 테이블 DDL, 문서 192개의 지식 적재 SQL, Agent Spec과 청크 갱신 도구를 볼 수 있습니다. [DB Assistant 예제](examples/db-assistant-agent/README.ko.md)
- 스킬 참조 문서에는 티켓 조회 Agent, 문자열을 그대로 반환하는 Flow, 중복 주문 ID의 입력 위치를 보존하는 병렬 Flow가 있습니다. [Agent와 Flow 작성 예제](skills/agent-engine-builder/references/authoring.md) · [병렬 Flow 예제](skills/agent-engine-builder/references/patterns.md#complete-example-for-a-parallel-batch)

## 문서 유지보수

루트와 각 예제의 사용자 안내는 같은 폴더에 영어 `README.md`와 한국어 `README.ko.md`로 둡니다. 새 예제를 추가하거나 명령어, 실행 조건, 데이터 출처를 바꿀 때는 두 문서를 같은 커밋에서 갱신합니다. 각 언어판에서 같은 언어의 예제 안내로 연결하고, SQL·Agent Spec·Python 도구는 공통 파일을 사용합니다. Codex 스킬 지침과 참조 문서는 영어이며, 스킬은 사용자의 언어로 답하도록 설정되어 있습니다.

각 예제의 Agent Spec을 기준으로 Mermaid 요약 그래프와 펼쳐 보는 전체 그래프를 작성합니다. Flow는 제어 간선·분기값·하위 Flow를 따라 그리고, 실행 중 모델이 도구를 선택하는 Agent는 모델과 선택 가능한 도구를 연결합니다. 도구별 역할, 호출 노드 또는 Agent, 입력·출력 포트를 표에 적습니다. 도구가 없는 명세는 그 사실을 표시합니다. 명세를 변경할 때 두 언어의 그래프와 도구 표도 함께 갱신합니다.

## 출처와 라이선스

이 프로젝트는 Oracle의 공식 `oracle-agent-engine-builder` 스킬을 바탕으로 설계·검토·생성·실행 지침을 구성했습니다. 로컬에서 작성한 Agent와 Flow 예제, SQL·OCI 설정 예제, 실행 결과 검증 절차를 추가했습니다. [Oracle 공식 원본과 참조 문서](https://github.com/oracle/skills/tree/ee12fa7d60f6cfd4ec67dc60656a85bde451096a/db/agent-engine)

이 저장소에서 배포하는 스킬, 문서, 포함된 예제에는 Universal Permissive License(UPL) 1.0이 적용됩니다. 링크로 참조하는 외부 문서는 해당 발행처의 이용 조건을 따릅니다. [프로젝트 라이선스](LICENSE.txt) · [설치 폴더에 포함된 라이선스](skills/agent-engine-builder/LICENSE.md)
