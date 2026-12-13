# Agent Engine Builder

[English](README.md) | 한국어

Oracle AI Database Agent Engine용 Agent와 Flow의 명세(Agent Spec JSON)를 설계하고 검토하는 커뮤니티 스킬입니다. 명세를 생성하고 `DBMS_AI_AGENT`로 실행하는 SQL을 작성할 수 있습니다. 포함된 명세는 Agent Spec 26.1.0을 대상으로 합니다.

**SQLcl에서 DB Assistant로 느린 업무 화면 조사하기** · [35초 전체 데모 보기 (MP4)](examples/db-assistant-agent/demo/top-sql.ko.mp4)

<a href="examples/db-assistant-agent/demo/top-sql.ko.mp4">
  <picture>
    <source media="(max-width: 480px)" srcset="examples/db-assistant-agent/demo/top-sql.ko.compact.gif">
    <img src="examples/db-assistant-agent/demo/top-sql.ko.gif" alt="SQLcl에 질문을 입력하고 EXECUTE_AGENT로 DB_ASSISTANT_V1을 직접 호출합니다. 두 컬럼 승인 후 SQL 5개를 측정하고, 후속 질문은 같은 측정값을 사용합니다.">
  </picture>
</a>

## 스킬 설치

저장소를 복제한 뒤, 저장소 루트에서 아래 명령으로 Codex 사용자 스킬 디렉터리에 처음 설치할 수 있습니다.

```sh
mkdir -p ~/.codex/skills
test ! -e ~/.codex/skills/agent-engine-builder && cp -R skills/agent-engine-builder ~/.codex/skills/
```

새 Codex 세션에서 `$agent-engine-builder`를 호출하면 질문한 언어로 답합니다. 설치 폴더에는 스킬 지침과 참조 문서, 라이선스가 함께 들어 있습니다. [스킬 지침](skills/agent-engine-builder/SKILL.md)

## 예제

- **DB Assistant**는 Oracle 데이터 딕셔너리와 문서 지식을 활용하는 Flow입니다. 예제에서 테이블 DDL, 문서 192개의 지식 적재 SQL, Agent Spec과 청크 갱신 도구를 볼 수 있습니다. [DB Assistant 예제](examples/db-assistant-agent/README.ko.md)
- 스킬 참조 문서에는 티켓 조회 Agent, 문자열을 그대로 반환하는 Flow, 중복 주문 ID의 입력 위치를 보존하는 병렬 Flow가 있습니다. [Agent와 Flow 작성 예제](skills/agent-engine-builder/references/authoring.md) · [병렬 Flow 예제](skills/agent-engine-builder/references/patterns.md#complete-example-for-a-parallel-batch)

## 출처와 라이선스

이 프로젝트는 Oracle의 공식 `oracle-agent-engine-builder` 스킬을 바탕으로 설계·검토·생성·실행 지침을 구성했습니다. 로컬에서 작성한 Agent와 Flow 예제, SQL·OCI 설정 예제, 실행 결과 검증 절차를 추가했습니다. [Oracle 공식 원본과 참조 문서](https://github.com/oracle/skills/tree/ee12fa7d60f6cfd4ec67dc60656a85bde451096a/db/agent-engine)

이 저장소에서 배포하는 스킬, 문서, 포함된 예제에는 Universal Permissive License(UPL) 1.0이 적용됩니다. 링크로 참조하는 외부 문서는 해당 발행처의 이용 조건을 따릅니다. [프로젝트 라이선스](LICENSE.txt) · [설치 폴더에 포함된 라이선스](skills/agent-engine-builder/LICENSE.md)
