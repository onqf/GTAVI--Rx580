## Perfil recomendado (15–16 GB de RAM)

Use `run_lowram.ps1` com `rx580-perfiles/live_lowram.txt`.
Foi o perfil que carregou a cidade numa RX 580 8 GB com 15,4 GB de RAM
(~1–2 fps). `run_extreme.ps1` é a variante agressiva (640x360),
experimental e com qualidade visual reduzida.

# Old Wolf — perfis/scripts de baixa RAM (RX 580 / ~15 GB)

Arquivos auxiliares para rodar o fork **Old Wolf** (`bymsec/victory-rx580`, branch `rx580-main-fps`) em máquinas com pouca RAM. **Nenhum arquivo do jogo está incluído.**

## Pré-requisitos

- Release `OldWolf-rx580.zip` v0.1.1: https://github.com/bymsec/victory-rx580/releases
- .NET 8 Desktop Runtime x64
- Seus próprios arquivos do jogo (com `game_scarlett_master.exe`)
- Windows x64, CPU com AVX2, RX 580 (ou GPU sem mesh shader)

## Estrutura esperada

Coloque os scripts **ao lado de uma pasta `OldWolf`** com o release extraído:

```
pasta/
├─ OldWolf/            <- release extraído (OldWolf.exe, victory/, rx580/, fidelityfx/)
├─ run_lowram.ps1
├─ run_extreme.ps1
├─ integrity_check.ps1
├─ prepare_then_play.ps1
├─ my_prepare_then_play.ps1
└─ rx580-perfiles/
   ├─ live_lowram.txt
   └─ live_extreme.txt
```

Copie também `live_lowram.txt` e `live_extreme.txt` para `OldWolf\rx580\` (é onde os scripts leem).

## Uso

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
.\run_lowram.ps1     # perfil moderado (960x540, tex_cap=128)
.\run_extreme.ps1    # perfil agressivo (640x360, tex_cap=64)
```

Preparação dos shaders (uma vez, necessária para a cidade aparecer):

```powershell
$env:VICTORY_CACHE_DIR = "$env:LOCALAPPDATA\OldWolf\cache"
& .\OldWolf\victory\victory.exe translate --cache --jobs 4 "D:\Games\GTA6"
```

Integridade da pasta do jogo (baseline/verify):

```powershell
.\integrity_check.ps1 -Mode snapshot -GameDir 'D:\Games\GTA6'
.\integrity_check.ps1 -Mode verify   -GameDir 'D:\Games\GTA6'
```

## Avisos importantes

- RAM livre, cache, logs e saves ficam em `%LOCALAPPDATA%\OldWolf` — **nada é gravado na pasta do jogo**.
- 15,4 GB está abaixo do recomendado (20–24 GB). Os perfis reduzem consumo, mas **não eliminam** paradas por falta de RAM.
- Problemas conhecidos do build: ~1–2 fps, plantas rosa/roxas, crashes `0xC0000005`, tela branca sob pressão de memória.
- O perfil extreme troca qualidade visual por mais tempo de execução.
- Código derivado do projeto Old Wolf / VIctory — respeite a licença **GPL-3.0-or-later**. Este pacote contém apenas scripts/configurações auxiliares.
