# MyRobloxGame

Rojo 7 + Luau 클릭 공격(RemoteEvent) 테스트 프로젝트입니다.
마우스 왼쪽 클릭 또는 터치로 가장 가까운 대상(NPC 더미·다른 플레이어)을 공격하고, 맞은 대상 위에 데미지 숫자가 잠깐 떠오릅니다.

## 구조

```
default.project.json
src/
  shared/CombatConfig.luau        공격 수치·RemoteEvent 이름 설정
  shared/Remotes.luau             서버는 RemoteEvent 생성, 클라이언트는 WaitForChild로 수신
  server/CombatServer.server.luau leaderstats(Hits/Kills), 쿨다운·사거리 검증, 데미지 처리
  client/CombatClient.client.luau 클릭/터치 입력, 데미지 숫자 표시
```

Rojo가 만들어 주는 위치:

| 파일 | Roblox Studio 위치 |
| --- | --- |
| `src/shared` | `ReplicatedStorage.Shared` |
| `src/server` | `ServerScriptService.Server` |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` |

## 실행 방법

1. Rojo 설치 (Aftman 사용 시 `aftman add rojo-rbx/rojo`) 후 이 폴더에서:

   ```
   rojo serve
   ```

2. Roblox Studio에서 새 Baseplate를 열고 **Rojo 플러그인 → Connect** 를 누릅니다.
   `localhost:34872` 기본값 그대로 연결하면 `ReplicatedStorage.Shared`, `ServerScriptService.Server`, `StarterPlayer.StarterPlayerScripts.Client` 가 동기화됩니다.

3. 테스트용 더미 만들기: **Avatar** 탭의 **Rig Builder → R15 → Dummy** 로 더미를 추가하고, 스폰 지점에서 몇 스터드 떨어진 곳에 놓습니다. (Workspace 바로 아래든 폴더 안이든 인식됩니다.)

4. **Play** 를 누르고 더미를 향해 마우스 왼쪽 클릭(모바일은 터치)하면
   - 더미 머리 위에 `-15` 데미지 숫자가 떠올랐다 사라지고
   - 상단 리더보드의 `Hits` 가 1씩 오르고, 더미가 죽으면 `Kills` 가 오릅니다.

   사거리(14 스터드)를 벗어나면 아무 일도 일어나지 않습니다.

5. 다른 플레이어와 같이 테스트하려면 **Test → Clients and Servers → 2 Players** 로 플레이하면 서로를 때릴 수 있습니다.

## 수치 조정

`src/shared/CombatConfig.luau` 에서 바꿉니다.

| 값 | 기본값 | 설명 |
| --- | --- | --- |
| `COOLDOWN` | `0.45` | 공격 간격(초). 서버와 클라이언트 양쪽에서 검사 |
| `DAMAGE` | `15` | 1회 데미지 |
| `RANGE` | `14` | 공격 사거리(스터드) |
| `REMOTE_FOLDER` | `"Remotes"` | `ReplicatedStorage` 아래 RemoteEvent 폴더 이름 |
| `ATTACK_EVENT` | `"CombatAttack"` | 공격 요청 RemoteEvent 이름 |
| `HIT_FEEDBACK_EVENT` | `"CombatHitFeedback"` | 데미지 표시 RemoteEvent 이름 |
| `HIT_FEEDBACK_DURATION` | `0.7` | 데미지 숫자가 떠오르며 사라지는 시간(초) |
| `HIT_FEEDBACK_DISTANCE` | `100` | 데미지 숫자가 보이는 최대 거리 |

## 참고

- 데미지 판정과 쿨다운은 모두 서버에서 다시 검증합니다. 클라이언트는 요청만 보냅니다.
- 별도 빌드 파일이 필요하면 `rojo build -o MyRobloxGame.rbxlx` 로 Studio에서 바로 여는 파일을 만들 수 있습니다.
