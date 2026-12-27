# Cabral Hub

App para Roku TV, instalado pelo modo desenvolvedor. A tela inicial é um hub com os apps numa lista à esquerda e a prévia do app em foco à direita. Por enquanto o único app é o **Plasma**.

![Hub](docs/prints/hub.jpg)

## Telas

| | |
|---|---|
| ![Início do Plasma](docs/prints/plasma-inicio.jpg) | ![Continuar assistindo](docs/prints/plasma-continuar.jpg) |
| ![Para você](docs/prints/plasma-para-voce.jpg) | ![Página da série](docs/prints/plasma-serie.jpg) |
| ![Episódios](docs/prints/plasma-episodios.jpg) | ![Configurações](docs/prints/configuracoes.jpg) |

Os títulos, capas e sinopses nos prints vêm do painel e do TMDB configurados na TV; o app não traz conteúdo nenhum.

## Plasma

TV ao vivo, filmes e séries a partir de listas M3U e de uma conta Xtream (listas no formato `.../get.php?username=U&password=S`). Roda inteiro na Roku, sem precisar de PC:

- **Ao vivo**: os canais das listas, testados na própria TV, com guia e troca de canal pelo controle. Canal fora do ar pula sozinho para o próximo.
- **Filmes e séries**: catálogo do painel, com destaques, "Continuar assistindo", "Minha lista" e recomendações pelo TMDB (opcional).
- **Player**: pausa com o título e a sinopse, lista de episódios por temporada e o próximo episódio começando sozinho.

Este produto usa a API do TMDB, mas não é endossado nem certificado pelo TMDB.

## Configurações

O `*` do controle abre as configurações em qualquer tela sem vídeo: listas de canais, conta do painel, chave do TMDB, conteúdo adulto e informações do app. Tudo fica salvo na TV.

## Instalar na TV

1. Ative o modo desenvolvedor na Roku: no controle, **Home 3x, Cima 2x, Direita, Esquerda, Direita, Esquerda, Direita**. Aceite os termos, defina a senha e deixe reiniciar.
2. Salve a senha em `~/.config/roku-dev` (uma linha).
3. Opcional: as listas iniciais em `~/.config/cabral-hub/plasma.json` (`{"listas": ["https://..."]}`) e a chave do TMDB em `~/.config/cabral-hub/tmdb` (ou na variável `TMDB_KEY`). Também dá para configurar tudo depois, pelo `*`.
4. Rode `./deploy.sh`. Ele acha sozinho a Roku com o modo desenvolvedor ligado; com mais de uma na rede, diga qual com `ROKU_NOME="Nome da TV"` ou `ROKU_IP=...`. Com `PLASMA_ADULTOS=1`, o conteúdo adulto já vem liberado.

Logs de depuração: `nc <ip-da-tv> 8085`.

## Atualização

O app se atualiza sozinho pelos releases deste repositório, sem precisar do computador:

- O que a TV instala é um pacote pequeno (`shell/`) com a abertura e uma cópia do app. O app em si (hub, Plasma, configurações) é uma biblioteca de componentes da Roku (`components/`, `images/`, `fonts/`).
- Ao abrir, o pacote pergunta ao GitHub pelo último release. Se ele for mais novo que a cópia embutida, carrega o `cabral-hub-app.zip` do release; senão, ou se o GitHub não responder, usa a embutida.
- Nas configurações, **Atualização** mostra a versão em uso e tem o botão **Procurar agora**.

Para publicar uma versão: `./release.sh 1.2.0 "o que mudou"`. Ele troca a versão em `shell/manifest`, monta tudo com o `build.sh`, faz o commit e a tag e cria o release com o zip. O repositório de onde a TV procura fica em `atualizacao_repo`, no `shell/manifest`: um fork só precisa trocar ali.

O pacote em si (abertura, ícones, a cena `Boot`) só muda com um `./deploy.sh` novo.

## Marca

- `design/gerar-marca-hub.sh`: logo, ícones e abertura do Cabral Hub (a partir de `design/cabral-hub-pecas.html`).
- `design/gerar-marca.sh`: peças do Plasma (a partir de `design/plasma-marca.html`).

Os mockups de cada tela ficam em `design/`.

## Adicionar um app novo

1. Crie o componente em `components/<app>/` (um `Group` que cuida do próprio foco e das teclas).
2. Registre em `appList()` em `components/Hub.brs`.

## Licença

Código sob a licença [MIT](LICENSE). Materiais de terceiros seguem as próprias licenças: fonte Space Grotesk ([SIL Open Font License](fonts/SpaceGrotesk-OFL.txt)) e ícones Lucide ([ISC](images/icons/LICENSE-lucide.txt)).
