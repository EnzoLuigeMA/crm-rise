# AGENTS.md — estado do projeto Chronos (crm-rise)

Arquivo de passagem entre agentes (Claude Code e Codex). Atualize ao concluir uma tarefa.

## Estado em 11/12/2026 (em produção)

- Domínio `chronos.risehub.com.br`: caiu porque o DNS (zona na Hostinger, ns dns-parking) apontava A records para a Hostinger. Corrigido pelo dono com `CNAME chronos → cname.vercel-dns.com`. Se cair de novo, checar DNS antes do código.
- **Rebranding** (antiga branch `rebrand/chronos-premium`, merge na `main`): produto renomeado para **Chronos** "by Rise Hub", dark mode, Montserrat, gradiente #4F00B6 → #C20060, símbolo RSH do site novo. Direção e tokens: `REBRAND.md`. Screenshots: `docs/rebrand/`. `sw.js` estático (network-first). Filtro por origem (`entry_point`) e rótulos em `ENTRY_POINT_LABELS`; `cleanObservacao()` esconde o sufixo `[ref …]`.
- **Backend** (antiga branch `fix/chronos-backend`, merge na `main`): migrations em `supabase/migrations/`, todas JÁ APLICADAS no Supabase `ibidukamkkgsurqswsvf` (versões dos arquivos = versões no banco):
  - `chronos_rls_hardening`: uma policy por tabela com `is_crm_member()` (+ RESTRICTIVE `crm_members_only`); `crm_users` sem auto-promoção a admin; `is_crm_member/is_crm_admin` exigem `ativo`; grants de anon reduzidos.
  - `chronos_lead_intake`: triggers `chronos_copia_lead` em `rise_hub.leads` (site institucional), `paginas_premium.briefings` e `ops.risehub_leads` (Meta lead forms via n8n) copiam para `public.leads_rise_hub` via `crm_ingest_lead`. Dedup: mesmo e-mail (qualquer data) ou telefone em 30 dias → só nota "Sistema" em `crm_atividades`.
  - `chronos_drop_duplicate_indexes`, `chronos_skip_meta_webhook` (webhook `atualizasupabaserise` não dispara para `entry_point = 'meta_lead_form'`, que já é avisada pelo workflow "Rise Hub — Leads Meta → Corporate"), `chronos_revoke_anon_leftovers` (anon só INSERT em leads/bookings).
- Origem do lead: `entry_point` (`site_institucional`, `paginas_premium_briefing`, `meta_lead_form`, `landing_page`, `direto`, `instagram`, `bio_instagram`, `facebook_ad`, `campanha_meta`, `google`, `agendamento`, `diagnostico`, `diagnostico_full`), `id_origem` (`SITE-RISE`, `PAGINAS-PREMIUM`, `META-FORM`, `LP-IA`), `utm_*`.
- 11/12/2026: a pedido do dono, todos os leads em aberto (novo/agendado/proposta_enviada, 18) foram marcados `perdido`, com nota em `crm_atividades` e backup em `chronos_bkp.leads_status_20261211` (schema sem acesso pela API).
- Todo INSERT em `leads_rise_hub` (exceto Meta lead form) dispara aviso no grupo Corporate do WhatsApp. Testes: em transação com rollback e `alter table … disable trigger atualizasupabaserise` dentro dela.

## Dashboard por período (branch `feat/dashboard-periodo`, preview — NÃO está na `main`)

- Seletor de período no cabeçalho do Dashboard (`PeriodControl`): meses com dados + mês atual, "Últimos 30 dias", "Ano de AAAA", "Tudo", com setas de mês anterior/próximo. Padrão = mês atual; escolha salva em `localStorage` (`chronos_dash_period`: `m:AAAA-MM`, `30d`, `y:AAAA`, `all`).
- Critérios (em `computePeriodStats`): **Leads** = criados no período (`created_at`, sem parciais). **Conversões / valor convertido** = leads hoje `convertido`, na data da atividade `mudanca_status` para "convertido"; sem atividade, vale `created_at`. **Perdidos** = leads hoje `perdido`, na data da atividade para "perdido"; sem atividade, `created_at`. **Voltaram** = leads com atividade `mudanca_status` de `metadata.origem = 'lead_voltou'` no período (não entram de novo em Leads). **Taxa** = conversões ÷ leads do período. **Abandonos** = parciais criados no período.
- O encerramento em massa (`metadata.origem` começando com `encerramento_em_massa`) é ignorado como data de perda: aqueles 18 leads contam como perdidos no mês em que foram criados. O `de` dessas atividades ainda serve para saber a etapa alcançada no funil.
- Atividades antigas não têm `metadata {de, para}`: `parseStatusChange` lê o texto "Status alterado de X para Y" (rótulos de `STATUS_CONFIG`). Se os rótulos mudarem, manter o mapeamento.
- Comparação: mês fechado vs mês anterior inteiro; mês/ano em andamento vs o mesmo trecho do anterior ("vs 1–11 nov"); 30 dias vs 30 dias anteriores; "Tudo" sem comparação.
- Única leitura nova: `useStatusHistory` faz um `select lead_id,created_at,descricao,metadata` em `crm_atividades` com `tipo=eq.mudanca_status` ao abrir o Dashboard (e quando muda o número de convertidos/perdidos). Queries existentes e refresh de 30s intactos.
- Gráficos em SVG/HTML sem biblioteca: série por dia (ou por mês em Ano/Tudo) com conversões sobrepostas no mesmo eixo e alternância Gráfico/Tabela; funil por etapa alcançada (histórico de status) com taxa entre etapas + faixa "situação hoje"; leads por origem (Entrada = `entry_point` com `ENTRY_POINT_LABELS`, ou Fonte = `utm_source`); ranking de campanhas (leads, conversões, taxa). Tooltip único (`useChartTip`) por mouse, toque e teclado. Cores de série `--viz-leads` / `--viz-conv` validadas com o script da skill dataviz.
- Screenshots (dados fictícios, cópia fora do repo): `docs/dashboard/`.
- Dados reais hoje: leads de mar–jul/2026; dezembro abre vazio ("Sem leads em dezembro ainda") com atalho para o último mês com leads. Só 1 das 4 conversões tem atividade "para Convertido"; as outras caem na data de criação.

## Regras do repo

- Single-file sem build: tudo em `index.html` (React 18 via CDN + Babel no navegador).
- Não alterar lógica de dados, nomes de tabelas/colunas, queries, auth, `SUPABASE_URL`/`SUPABASE_ANON_KEY` nem o refresh silencioso de 30s sem pedido explícito.
- Validar com `node tools/check-jsx.js` antes de commitar.
- Commits com o e-mail noreply do GitHub já usado no histórico (a Vercel não builda com outro).
- Deploy: Vercel, projeto `crm-rise`. Push na `main` = produção; outras branches = preview.

## Pendências

- (resolvido 11/12) Lead que volta: migration `chronos_reabre_lead_que_volta` — trigger BEFORE INSERT `chronos_lead_que_volta` em `leads_rise_hub` casa por e-mail ou telefone (qualquer data); perdido/parcial/pausado → reabre como `novo`, atividade `metadata.origem='lead_voltou'` e aviso "🔁 Lead voltou" no grupo (net.http_post → webhook n8n `atualizasupabaserise`, nó "Monta aviso" lê `record.reaberto`); em andamento → só nota. Não cria linha nova (antes o índice único de e-mail fazia o insert do /form e /lp2 falhar e o lead sumir). O id do formulário vira alias em `crm_lead_alias`; `update_lead_qualification` e `mark_lead_scheduled` resolvem via `crm_resolve_lead_id`. `bookings_rise_hub.lead_id` pode guardar o alias.
- RPCs anônimas `mark_lead_scheduled` (aceita só e-mail e sobrescreve notas), `lead_exists` (enumeração), `update_lead_qualification`: endurecer exige ajustar as páginas do forms-rise-hub.
- `diagnostico.html` (forms-rise-hub) usa PATCH/DELETE/return=representation como anon e não funciona mais; remover ou reescrever.
- Leads de site/Meta entram com `lead_score = 0`/COLD. Webhooks n8n sem autenticação. PK de `bookings_rise_hub` = `lead_whatsapp`.
- UTMs Meta conferidas em 11/12 (campanha "RISE | Leads Site | Pixel Lead | dez-26", 90 anúncios com utm completo; /lp e /lp2 corrigidos para gravar utm_term/utm_content/gclid). Google Ads da Rise não conferido (sem developer token local).
