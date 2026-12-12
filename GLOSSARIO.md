# Glossário canônico de localização pt-BR

Este arquivo é a **fonte da verdade** para a tradução. Ele é enviado ao modelo
junto com o `AGENTS.md` em toda execução da esteira. Divergência nova exige
decisão explícita aqui — não improviso dentro de um PR.

## 1. Marcas e termos intocáveis

Estes termos **nunca** são traduzidos, flexionados ou escritos de outra forma:

| Termo | Observação |
|---|---|
| Nuvio, NuvioMobile | nome do projeto |
| Plex, Silo, Trakt, MDBList, TMDB, IMDb | serviços e catálogos |
| Usenet, NZB, NNTP, PAR2, RAR | protocolos e formatos |
| TorBox | provedor |
| Android, Android TV, iOS, Chromecast, Fire TV | plataformas |
| libmpv, ExoPlayer, Media3 | componentes técnicos |
| Sentry, Crowdin, GitHub, DeepSeek | ferramentas |
| PIN | código de acesso do perfil |

Regra: marca em início de frase mantém a grafia original, com maiúscula como a
marca usa. Não criar plural, artigo ou sufixo em marca (`os Plex` está errado;
use `o Plex`).

## 2. Termos padrão de interface

| EN | pt-BR canônico | Nota |
|---|---|---|
| Settings | Configurações | |
| Addon / Add-on | addon / addons | minúsculo, sem hífen |
| Player | player | minúsculo |
| Playback | reprodução | |
| Streaming | streaming | |
| Download | download / baixar | substantivo vs verbo |
| Subtitle | legenda | |
| Audio track | faixa de áudio | |
| Library | biblioteca | |
| Watchlist | Minha lista | manter o rótulo curto |
| Collection | coleção | |
| Cast | elenco | |
| Rating | avaliação | |
| Season | temporada | |
| Episode | episódio | |
| Release (Usenet) | lançamento | |
| Provider | provedor | |
| Indexer | indexador | |
| Server | servidor | |
| Cache | cache | |
| Diagnostics | diagnósticos | |
| Notifications | notificações | |
| Backup / Restore | backup / restauração | |
| Sign in / Log in | entrar | |
| Sign out / Log out | sair | |
| Profile | perfil | |
| Pin (fixar) | fixar / fixado | não confundir com PIN |
| Badge | emblema | máximo 14 caracteres |

## 3. Regras de estilo

1. **Caixa de frase**: `Configurações avançadas`, não `Configurações Avançadas`.
2. **Sem gerúndio**: `Baixando…` vira `Baixando` só se o EN usar; prefira
   `Download em andamento`.
3. **Pontuação final** só quando o EN tiver.
4. **Placeholders** (`%1$s`, `%2$d`, `{0}`) são preservados byte a byte, na mesma
   ordem relativa. Divergência é erro de build.
5. **Plurais**: cada `quantity` do EN (`one`, `other`) vira exatamente uma
   `quantity` igual no pt-BR, na mesma ordem. Não criar `many`/`few`.
6. **Limites de layout**: emblema ≤ 14, rótulo de seção ≤ 32, descrição ≤ 100
   quando possível.
7. **Escapes**: `&` vira `&amp;`, `<` vira `&lt;`, `>` vira `&gt;`; apóstrofo é
   literal no XML Android.
8. **Nunca** traduzir nome de chave, nome de arquivo ou termo entre crases.

## 4. Como propor mudança

1. Abra uma issue descrevendo o termo e o contexto de tela.
2. A mudança entra primeiro neste arquivo, com justificativa.
3. Só depois a esteira aplica a nova grafia nos catálogos.
