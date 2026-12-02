#!/usr/bin/env node
/*
 * Corrige o flutter_service_worker.js gerado pelo `flutter build web` para o
 * app funcionar sem internet. Rodar DEPOIS de cada build web:
 *
 *   flutter build web --release --no-web-resources-cdn --base-href /painel/app/ -o <saida>
 *   node tool/corrige_service_worker.js <saida>
 *
 * Problemas do worker padrão do Flutter 3.32 que isto resolve:
 *
 * 1. Subcaminho: o worker identifica cada arquivo pelo endereço menos o
 *    domínio ("painel/app/main.dart.js"), mas a lista dele usa o caminho
 *    relativo ("main.dart.js"). Publicado em /painel/app/ (produção), nunca
 *    achava nada e não servia NADA do cache: sem internet o app não abria.
 *    Aqui a referência passa a ser o escopo do worker.
 * 2. Página inicial: só ficava guardada a partir da segunda visita, e sem
 *    plano B. Agora qualquer abertura (navegação) usa a página guardada, com
 *    o index.html como reserva, e com sinal fraco desiste da rede em 4 s.
 * 3. Arquivos usados só em algumas telas (imagens, fontes) só eram guardados
 *    quando apareciam com internet. Agora são baixados ao instalar o worker.
 *    Ficam de fora os arquivos de depuração (.symbols), o skwasm (não usado)
 *    e as duas variantes do canvaskit, que são grandes: a variante que o
 *    aparelho usa é guardada quando ele a carrega (o app recarrega ao
 *    instalar o worker, e esse carregamento já passa pelo worker).
 *
 * O motor gráfico (canvaskit) precisa vir do próprio site: compilar com
 * --no-web-resources-cdn. Vindo do servidor do Google, o worker não guarda.
 */
const fs = require('fs');
const path = require('path');

const dir = process.argv[2];
if (!dir) {
  console.error('uso: node tool/corrige_service_worker.js <pasta do build web>');
  process.exit(2);
}
const arq = path.join(dir, 'flutter_service_worker.js');
// O arquivo gerado mistura CRLF e LF: normaliza para os trechos baterem.
let sw = fs.readFileSync(arq, 'utf8').replace(/\r\n/g, '\n');
if (sw.includes('APPCOLETA_SW_CORRIGIDO')) {
  console.log('já corrigido: ' + arq);
  process.exit(0);
}

function troca(de, para, quantas) {
  const partes = sw.split(de);
  if (partes.length - 1 !== quantas) {
    console.error('ERRO: esperava ' + quantas + ' ocorrência(s) de:\n' + de + '\nachou ' + (partes.length - 1) +
      '. O Flutter mudou o service worker: revise este script.');
    process.exit(1);
  }
  sw = partes.join(para);
}

// 1. Base = escopo do worker (ex.: https://site/painel/app), não o domínio.
troca('var origin = self.location.origin;', 'var origin = BASE;', 2);
troca('async function downloadOffline() {\n  var resources = [];',
  'async function downloadOffline() {\n  var origin = BASE;\n  var resources = [];', 1);

// 2. Qualquer navegação (abrir o app, atalho, recarregar) é a página inicial.
troca("  if (event.request.url == origin || event.request.url.startsWith(origin + '/#') || key == '') {",
  "  if (event.request.mode === 'navigate' || event.request.url == origin || event.request.url.startsWith(origin + '/#') || key == '') {", 1);

// Página inicial: rede com prazo; sem resposta, a guardada (ou o index.html).
troca(`function onlineFirst(event) {
  return event.respondWith(
    fetch(event.request).then((response) => {`,
`function onlineFirst(event) {
  var comPrazo = new Promise((resolve, reject) => {
    var t = setTimeout(() => reject(new Error('sem resposta da rede')), 4000);
    fetch(event.request).then((r) => { clearTimeout(t); resolve(r); }, (e) => { clearTimeout(t); reject(e); });
  });
  return event.respondWith(
    comPrazo.then((response) => {
      if (!response || !response.ok) throw new Error('resposta ' + (response && response.status));`, 1);
troca(`        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          throw error;
        });`,
`        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          return cache.match('index.html').then((r) => {
            if (r != null) return r;
            return cache.match(BASE + '/').then((r2) => {
              if (r2 != null) return r2;
              throw error;
            });
          });
        });`, 1);

// 3. Ao ativar, baixa o que falta para funcionar offline (sem os arquivos grandes).
troca(`      // Claim client to enable caching on first launch
      self.clients.claim();
      return;
    } catch (err) {`,
`      // Claim client to enable caching on first launch
      self.clients.claim();
      guardarParaOffline();
      return;
    } catch (err) {`, 1);
troca(`        // Claim client to enable caching on first launch
        self.clients.claim();
        return;
      }`,
`        // Claim client to enable caching on first launch
        self.clients.claim();
        guardarParaOffline();
        return;
      }`, 1);

sw = `// APPCOLETA_SW_CORRIGIDO: ajustado por tool/corrige_service_worker.js (uso offline em subcaminho).
` + sw.replace("const CACHE_NAME = 'flutter-app-cache';", `const CACHE_NAME = 'flutter-app-cache';
// Endereço base do app = escopo do worker, sem a barra final.
const BASE = self.registration.scope.replace(/\\/$/, '');`) + `
// Baixa para o cache o que ainda não está lá, exceto arquivos grandes que o
// aparelho pode nem usar (o canvaskit em uso é guardado quando é carregado).
async function guardarParaOffline() {
  try {
    var cache = await caches.open(CACHE_NAME);
    var tem = {};
    for (var req of await cache.keys()) {
      var k = req.url.substring(BASE.length + 1);
      tem[k == '' ? '/' : k] = true;
    }
    var faltam = Object.keys(RESOURCES).filter((k) => !tem[k] && k != '/' &&
      !/\\.symbols$|(^|\\/)skwasm|^canvaskit\\/|NOTICES$/.test(k));
    for (var k of faltam) {
      try {
        var r = await fetch(new Request(k, {'cache': 'reload'}));
        if (r && r.ok) await cache.put(new Request(k), r);
      } catch (e) { /* sem rede: tenta de novo na próxima ativação */ }
    }
  } catch (e) {
    console.warn('guardarParaOffline: ' + e);
  }
}
`;
fs.writeFileSync(arq, sw);
console.log('service worker corrigido: ' + arq);
