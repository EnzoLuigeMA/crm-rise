# Chronos — rebranding premium (dez/2026)

## Direção visual (resumo)

1. **Produto:** Chronos, o CRM "by Rise Hub". Ferramenta de uso diário do time comercial, no celular (PWA) e no desktop.
2. **Tom:** utilitário refinado, denso e calmo (referências: Linear, Attio, Raycast), em dark mode, com a identidade Rise como acento e não como papel de parede.
3. **Ideia memorável:** *Chronos = tempo*. No login, o símbolo RSH fica dentro de um mostrador de relógio (60 marcas girando devagar, um ponteiro magenta) com a frase "Cada lead no tempo certo."
4. **Motivo recorrente:** os três prismas do símbolo. Eles sobem na entrada do login, viram o loader do app (três barras chanfradas) e a marca na sidebar, na topbar e nos ícones do PWA.
5. **Cor:** base tinta `#05020f` com superfícies azul-noite violáceas em 4 níveis. O gradiente oficial magenta `#C20060` → violeta `#4F00B6` aparece só onde há marca ou ação principal: símbolo, botão primário, indicador da navegação ativa, filete de 1–2px em cartões, modal e painel.
6. **Cor de estado separada da marca:** azul (novo), âmbar (contatado), lilás (agendado), magenta claro (proposta), cinza (pausou), verde (convertido), vermelho (perdido). `parcial` é âmbar **tracejado e vazado**, para ler como "incompleto" mesmo sem cor.
7. **Tipografia:** Montserrat (manual da marca). O par Light/Bold do manual virou regra: números grandes em Light 300, títulos em Bold 700, rótulos em caixa alta 11px com tracking largo. Numerais tabulares em todo o app.
8. **Tokens:** tudo em CSS custom properties no topo do `<style>` (cores, escala tipográfica, espaçamento base 4, raios, sombras, movimento, layout).
9. **Layout desktop:** sidebar de 248px, topbar fina com trilha, indicador "Ao vivo" (o refresh de 30s) e data/hora.
10. **Layout celular:** topbar com menu e marca, **barra inferior** com 5 atalhos (Início, Pipeline, Leads, Parciais, Tarefas), tabelas que viram cartões, modais em folha inferior, alvos de toque de 40–48px, campos em 16px (sem zoom do iOS).
11. **Movimento:** curto e funcional (140–420ms): entrada de página, hover de card, folha/modal, painel lateral. Tudo desligado em `prefers-reduced-motion`.
12. **Acessibilidade:** texto com contraste ≥ 4.5:1 (o cinza antigo `#5a5678` reprovava), foco visível lilás, rótulos ligados aos campos, `aria-current`/`aria-pressed`/`aria-label`, link "Pular para o conteúdo", zoom do navegador liberado.
13. **Sem emoji como ícone:** todos trocados por SVG no mesmo traço dos ícones existentes.
14. **O que não mudou:** lógica de dados, tabelas/colunas, queries, auth, constantes do Supabase e o refresh silencioso de 30s. As linhas de lógica foram copiadas literalmente do `index.html` anterior.

## O que mudou por tela

| Tela | Mudanças |
|---|---|
| Login | Layout em duas colunas (marca + formulário), símbolo no mostrador, botão em gradiente, mostrar/ocultar senha, erro com `role="alert"`. No celular vira coluna única com o botão acima da dobra. |
| Sidebar / topbar | Marca "Chronos by Rise Hub" com o símbolo novo, item ativo com filete em gradiente, contador de parciais, usuário + sair no rodapé. Topbar nova; no celular, gaveta + barra inferior. |
| Dashboard | 6 métricas em cartões (valor convertido em destaque), faixa segmentada do funil + barras finas por fase, ranking de campanhas, leads recentes com avatar. Estados vazios próprios. |
| Pipeline | Colunas de altura cheia com cor da fase no topo, contador e botão "+" acessível, cards com hover, destaque da coluna durante o arraste, snap horizontal no celular. |
| Leads | Clínica como sublinha do nome, coluna de ações fixa à direita, confirmação de exclusão com texto. No celular cada linha vira um cartão. |
| Detalhe do lead | Painel com fundo escurecido (clique fora fecha), ações rápidas (WhatsApp/Ligar/E-mail) no topo, seletor de status em chips, score em anel, linha do tempo sem emoji. |
| Parciais | Cartões tracejados em âmbar, badge "Parcial / Incompleto" vazado, follow-up em destaque. |
| Campanhas | 3 métricas + tabela; no celular vira cartões. |
| Tarefas | Filtros em chips, checkbox com alvo de 44px, ícone por tipo, prioridade em badge, atraso em vermelho. |
| Configurações | Perfil, equipe e bloco de código do formulário no novo padrão. |
| Modais / toasts / loading / erro | Modal com filete em gradiente (folha inferior no celular), toasts escuros com ícone, loader de três prismas, tela de erro com o símbolo. |

## Ajustes pedidos pelo backend (sem mudar queries)

- **Origem (`entry_point`):** rótulos para `site_institucional` ("Site institucional"), `paginas_premium_briefing` ("Páginas Premium") e `meta_lead_form` ("Formulário Meta"), além dos dois que já existiam. Valor desconhecido aparece como veio do banco.
- **Filtro por origem em Leads:** só no cliente, aplicado sobre a lista já carregada e já filtrada por busca/status/fonte.
- **Detalhe do lead:** nova seção "Observação" (`observacao`, multilinha). `faturamento_mensal`, `autonomia_decisao` e `servicos_desejados` já apareciam. `utm_source=meta` com `utm_medium=lead_form` ganha a nota "formulário instantâneo".
- **Linha do tempo:** atividade com `user_id` nulo e `metadata.auto=true` aparece marcada como "Sistema".

## PWA

- Service worker agora é o arquivo estático `sw.js` (antes tentava registrar uma URL `blob:`, que o navegador recusa). Continua network-first; só intercepta GET do próprio site e guarda a última resposta boa como reserva para quando faltar rede. Chamadas ao Supabase e a CDNs não passam por ele.

- `manifest.json`: `name` "Chronos — CRM by Rise Hub", `short_name` "Chronos", cores `#05020f`.
- Ícones novos gerados do símbolo (fundo `#05020f`): `favicon-32`, `favicon-96`, `apple-touch-icon` (180), `icon-192`, `icon-512`, mais `icon.svg`.

## Screenshots

Em `docs/rebrand/`. As telas de login são do app real. As telas internas foram capturadas numa cópia local **fora do repo** com dados fictícios (nomes e contatos inventados), porque não há login de teste.
