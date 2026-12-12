# Agent Engine Builder

Oracle AI Database Agent Engine용 Agent와 Flow의 명세(Agent Spec JSON)를 설계하고 검토하는 커뮤니티 스킬입니다. 명세를 생성하고 `DBMS_AI_AGENT`로 실행하는 SQL을 작성할 수 있습니다. 포함된 명세는 Agent Spec 26.1.0을 대상으로 합니다.

## 스킬 설치

저장소를 복제한 뒤, 저장소 루트에서 아래 명령으로 Codex 사용자 스킬 디렉터리에 처음 설치할 수 있습니다.

```sh
mkdir -p ~/.codex/skills
test ! -e ~/.codex/skills/agent-engine-builder && cp -R skills/agent-engine-builder ~/.codex/skills/
```

새 Codex 세션에서 `$agent-engine-builder`를 호출합니다. 설치 폴더에는 스킬 지침과 참조 문서, 라이선스가 함께 들어 있습니다. [스킬 지침](skills/agent-engine-builder/SKILL.md)

## 예제

스킬 참조 문서에서 티켓 조회 Agent, 문자열을 그대로 반환하는 Flow, 중복 주문 ID의 입력 위치를 보존하는 병렬 Flow를 볼 수 있습니다. 별도로 실행할 수 있는 사례별 예제는 추후 추가합니다. [Agent와 Flow 작성 예제](skills/agent-engine-builder/references/authoring.md) · [병렬 Flow 예제](skills/agent-engine-builder/references/patterns.md#complete-example-for-a-parallel-batch) · [사례별 예제 폴더](examples/)

## 출처와 라이선스

이 프로젝트는 Oracle의 공식 `oracle-agent-engine-builder` 스킬을 바탕으로 설계·검토·생성·실행 지침을 구성했습니다. 로컬에서 작성한 Agent와 Flow 예제, SQL·OCI 설정 예제, 실행 결과 검증 절차를 추가했습니다. [Oracle 공식 원본과 참조 문서](https://github.com/oracle/skills/tree/ee12fa7d60f6cfd4ec67dc60656a85bde451096a/db/agent-engine)

이 저장소에서 배포하는 스킬, 문서, 포함된 예제에는 Universal Permissive License(UPL) 1.0이 적용됩니다. 링크로 참조하는 외부 문서는 해당 발행처의 이용 조건을 따릅니다. [프로젝트 라이선스](LICENSE.txt) · [설치 폴더에 포함된 라이선스](skills/agent-engine-builder/LICENSE.md)
