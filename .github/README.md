# OnePlus FINA SUSFS

[WildKernels/OnePlus_KernelSU_SUSFS](https://github.com/WildKernels/OnePlus_KernelSU_SUSFS)를 베이스로,
[cos-badgeall](https://github.com/jangsangin/cos-badgeall)에만 있던 기능을 얹은 OnePlus 15(6.12.69)용 빌더입니다.

| 브랜치 | 용도 |
|---|---|
| `main` | 원본과 똑같이 유지. **Sync fork 는 여기서만** |
| `fina` | 실제 작업과 빌드 |

## 빌드

Actions → **Build and Release OnePlus Kernels** → Run workflow → **Use workflow from: `fina`** → 나머지는 기본값 그대로 실행.

| 입력 | 기본값 | 설명 |
|---|---|---|
| `op_model` | `OP15-6.12.69` | `android16-6.12`, `android17-6.18` 전체 빌드도 가능 |
| `ksu_options` | FINASU / `release` | `release` = 최신 릴리스, `master` = 최신 개발본 |
| SUSFS 6.12 / 6.18 | 비움 | **비워두면 최신 해시를 자동으로 찾아 사용.** 새 버전에 문제가 있어 고정할 때만 입력 |

사용된 SUSFS 해시는 실행 결과의 Build Plan 요약에 표시됩니다.

## 6.12.69 기능

- 원본 기능 그대로: SUSFS, BBG, Droidspaces, NTSync, ADIOS, USB Arsenal, SDP 900mA, USB-ADB gate, TTL, IP set, Unicode fix, config.gz 위장
- cos-badgeall 에서 가져온 것: FinaSU, BORE, BBRv3(6.12), fgetpriority, VPN Hide, Re-Kernel, ASB wakeup blocker, exec gate, 네트워크 확장, AutoFDO, clang r584948, 순정 빌드 시각/uname
- 원본 최적화(`opt`)는 Sultan RCU / kernfs 두 가지만 켬 (schedutil 은 6.12.69 에 맞지 않고, fair 는 BORE 와 겹침)

켜고 끄기: `fina/overlay/devices.yml` 수정 → `python3 fina/prune.py` → 커밋.

## 커널 소스

원플러스의 6.12.69 정식 소스가 아직 없어 AOSP GKI `android16-6.12` 의 6.12.69 커밋(`242e1a07f878`)을 씁니다.
정식 소스가 공개되면 `manifests/a16/oneplus_15_6.12.69_gki_w.xml` 의 `kernel/common` 줄을 바꾸면 됩니다.

## 원본 업데이트 받기

1. GitHub 에서 `main` 브랜치 → **Sync fork** → Update branch
2. `git switch fina && git pull && bash fina/sync-upstream.sh`
3. 확인 후 `git push origin fina`

`fina` 브랜치에서는 Sync fork 를 누르지 마세요. 지운 기기 파일 때문에 충돌이 납니다. 2번 스크립트가 이 충돌을 자동으로 정리합니다.

Wild 패치 모음은 `fina/kernel_patches.ref` 의 커밋으로 고정되어 있고, 위 스크립트가 원본을 합칠 때 함께 갱신합니다.

## 폴더

| 위치 | 내용 |
|---|---|
| `fina/scripts/` | 빌드 단계별 스크립트 |
| `fina/overlay/devices.yml` | 남길 커널 버전, OP15-6.12.69 설정 |
| `fina/vendor/` | cos-badgeall 에서 가져온 도구와 소스 (출처: `krilikd/NOTICE.md`) |

원본 안내문은 루트의 [README.md](../README.md)에 있습니다.
