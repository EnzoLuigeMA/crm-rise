# AGENTS.md — estado do projeto Chronos (crm-rise)

Arquivo de passagem entre agentes (Claude Code e Codex). Atualize ao concluir uma tarefa.

## Estado em 11/12/2026

- **Branch `rebrand/chronos-premium`**: rebranding visual completo do `index.html` (produto renomeado para **Chronos**, "by Rise Hub"). Em preview na Vercel; **não foi feito merge na `main`** (aguarda aprovação do dono).
- **Branch `fix/chronos-backend`**: outro agente trabalha em RLS/triggers no Supabase. Não toca no `index.html`.
- Direção visual, tokens e lista de mudanças por tela: `REBRAND.md`. Screenshots: `docs/rebrand/`.

## Regras do repo

- Single-file sem build: tudo em `index.html` (React 18 via CDN + Babel no navegador).
- Não alterar lógica de dados, nomes de tabelas/colunas, queries, auth, `SUPABASE_URL`/`SUPABASE_ANON_KEY` nem o refresh silencioso de 30s sem pedido explícito.
- Validar com `node tools/check-jsx.js` antes de commitar.
- Commits com o e-mail noreply do GitHub já usado no histórico (a Vercel não builda com outro).
- Deploy: Vercel, projeto `crm-rise`. Push na `main` = produção; outras branches = preview.

## Pendências conhecidas (fora do escopo do rebranding)

- Service worker corrigido: agora é `sw.js` estático (network-first, só GET do próprio site). Validado em localhost; conferir o registro no preview/produção.
- Notas do backend incorporadas no front (rótulos e filtro de `entry_point`, `observacao` no detalhe, atividades automáticas como "Sistema"). Ver `REBRAND.md`.
- As telas internas do rebranding foram validadas com dados fictícios numa cópia local; falta uma passada com login real.
