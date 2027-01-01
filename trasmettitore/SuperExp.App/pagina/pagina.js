'use strict';
const pc = window.chrome.webview;
const $ = id => document.getElementById(id);
const chiedi = (comando, altro = {}) => pc.postMessage({ comando, ...altro });
const esiti = {
  Denied: 'Windows non ha avuto il permesso, quindi non è cambiato nulla. Riprova e scegli Sì.',
  DownloadFailed: 'Non riesco a scaricare Apollo. Controlla la connessione a Internet e riprova.',
  InstallFailed: 'Apollo non si è installato. Riavvia il PC e riprova.',
  Busy: 'C’è un gioco in streaming. Chiudilo e riprova: Apollo si deve riavviare.',
  Failed: 'La preparazione non è finita. Riprova; se succede ancora, riavvia il PC.',
};
const esitiPassword = {
  Denied: 'Windows non ha avuto il permesso, quindi la password è ancora quella di prima. Riprova e scegli Sì.',
  Busy: 'C’è un gioco in streaming. Chiudilo e riprova: Apollo si deve riavviare.',
  Failed: 'La password non è cambiata. Riavvia il PC e riprova.',
};
const fonti = { steam: 'Steam', xbox: 'Xbox', epic: 'Epic', ea: 'EA', ubisoft: 'Ubisoft', gog: 'GOG',
  battlenet: 'Battle.net', rockstar: 'Rockstar', riot: 'Riot', amazon: 'Amazon', manuale: 'Aggiunto da te' };
let stato = null, pagina = 'pc', noti = null, inModifica = null, collegaSteam = false;

// Nomi di giochi e dispositivi arrivano da fuori: entrano solo come testo.
function crea(tag, testo, classe) {
  const e = document.createElement(tag);
  if (testo) e.textContent = testo;
  if (classe) e.className = classe;
  return e;
}

function vai(nome) {
  pagina = nome;
  for (const s of document.querySelectorAll('main > section')) s.hidden = s.id !== nome;
  for (const b of document.querySelectorAll('nav [data-vai]'))
    b.dataset.vai === nome ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current');
  $('fatto').hidden = true;
  noti = stato && new Set(stato.dispositivi.map(d => d.id));
  chiedi('pagina', { nome });
}

function scheda(nome) {
  for (const b of document.querySelectorAll('[data-scheda]')) b.setAttribute('aria-selected', b.dataset.scheda === nome);
  for (const s of document.querySelectorAll('.scheda')) s.hidden = s.id !== nome;
}

function controllo(nome, va, testo) {
  const li = crea('li', '', va ? '' : 'no'), riga = crea('span');
  riga.append(crea('i', va ? '✓' : '!'), testo);
  li.append(crea('b', nome), riga);
  return li;
}

// Solo per giochi e launcher aggiunti a mano: gli altri seguono quello che c’è sul PC.
function comandi(g) {
  const riga = crea('div', '', 'comandi'), rinomina = crea('button', 'Rinomina', 'testuale'), togli = crea('button', 'Togli', 'testuale');
  rinomina.setAttribute('aria-label', `Rinomina ${g.titolo}`);
  togli.setAttribute('aria-label', `Togli ${g.titolo} dall’elenco`);
  rinomina.onclick = () => {
    inModifica = g.id;
    $('nome-gioco').value = g.titolo;
    $('rinomina').hidden = false;
    $('nome-gioco').select();
  };
  togli.onclick = () => chiedi('dimentica', { id: g.id });
  riga.append(rinomina, togli);
  return riga;
}

function disegna() {
  const s = stato, giochi = s.giochi.length;
  $('nome-pc').textContent = s.pc;
  $('versione').textContent = s.versione;
  $('quanti').textContent = giochi || '';

  $('avviso').hidden = !s.aggiornamento;
  $('testo-avviso').textContent = s.inAggiornamento ? `Scarico SuperExp ${s.aggiornamento}. La finestra si riaprirà da sola.`
    : s.aggiornamentoFallito ? 'Aggiornamento non riuscito. Chiudi il gioco aperto, controlla la rete e riprova.'
    : `È disponibile SuperExp ${s.aggiornamento}.`;
  $('aggiorna').hidden = s.inAggiornamento;

  const pronto = s.attivo && s.preparato && s.apollo.attivo;
  $('titolo-pc').textContent = s.inCorso ? `In gioco: ${s.inCorso}` : pronto ? 'Questo PC è pronto' : s.problema ? 'Qualcosa non va' : 'Manca un passaggio';
  $('sotto-pc').textContent = s.problema
    ?? (s.preparazione && !s.apollo.installato ? 'Scarico e installo Apollo. Ci vuole qualche minuto e lo schermo può lampeggiare un momento.'
      : !s.apollo.installato ? 'Lo streaming usa Apollo, un programma gratuito che qui manca. Lo scarico dalla sua pagina ufficiale e lo installo io, con lo schermo e il controller virtuali che gli servono. Windows ti chiederà il permesso.'
      : pronto && !s.regolabile ? 'Si gioca già. Manca solo il permesso di Windows per cambiare dalla TV le regolazioni di Apollo.'
      : s.daAggiornare && s.apollo.attivo ? 'Mentre giochi dalla TV il gioco si aprirà solo lì, e quando la TV si scollega tornerà lo schermo di questo PC. Devo scriverlo nelle impostazioni di Apollo, e Windows ti chiederà il permesso.'
      : pronto ? 'Puoi chiudere questa finestra: SuperExp resta attivo accanto all’orologio.'
      : 'Aggiungo SuperExp ad Apollo, lo avvio e apro il firewall solo per la rete di casa. Windows ti chiederà il permesso.');
  $('prepara').hidden = pronto && s.regolabile || !!s.problema;
  $('prepara').disabled = s.preparazione;
  $('prepara').textContent = s.preparazione ? 'Preparazione in corso' : !s.apollo.installato ? 'Installa Apollo e prepara' : pronto ? 'Attiva le regolazioni' : s.daAggiornare && s.apollo.attivo ? 'Completa l’aggiornamento' : 'Prepara questo PC';
  const esito = s.preparazione || pronto && s.regolabile ? null : esiti[s.esito];
  $('esito').hidden = !esito;
  $('esito').textContent = esito ?? '';
  $('controlli').replaceChildren(
    controllo('Streaming', s.apollo.attivo && s.preparato, !s.apollo.installato ? 'Apollo non trovato' : !s.apollo.attivo ? 'Apollo è fermo' : s.preparato ? 'Apollo collegato' : s.daAggiornare ? 'Da aggiornare' : 'Apollo da collegare'),
    controllo('Rete di casa', s.attivo && (s.preparato || s.daAggiornare), !s.attivo ? 'Non attiva' : s.preparato || s.daAggiornare ? 'Raggiungibile' : 'Firewall da aprire'),
    controllo('Regolazioni', s.regolabile, s.regolabile ? 'Si cambiano dalla TV' : 'Da attivare'),
    controllo('Giochi', giochi > 0, giochi === 1 ? '1 trovato' : giochi ? `${giochi} trovati` : 'Nessuno trovato'));

  // Solo se un dispositivo nuovo non può collegarsi senza. In ogni pagina: di solito è aperta "Aggiungi un dispositivo".
  $('apollo-password').hidden = !s.apollo.attivo || !s.apollo.aspetta;
  $('apollo-chi').textContent = s.apollo.aspetta ?? '';
  for (const e of $('apollo-password').elements) e.disabled = s.apollo.rinnovo;
  $('apollo-nuova').textContent = s.apollo.rinnovo ? 'Un momento' : 'Non la ricordo';
  const rinnovo = s.apollo.rinnovo ? null : esitiPassword[s.apollo.esitoRinnovo];
  $('apollo-esito').hidden = !rinnovo;
  $('apollo-esito').textContent = rinnovo ?? '';
  $('apollo-riprova').hidden = !s.apollo.riprova;
  $('apollo-riprova').textContent = s.apollo.riprova ? `Apollo è collegato. Ora riprova da ${s.apollo.riprova}.` : '';
  $('apollo-sbagliata').hidden = !s.apollo.sbagliata;
  $('apollo-nostra').hidden = !s.apollo.attivo || !s.apollo.nostra;

  // Senza rete resta il codice di riserva, che porta alla pagina delle versioni.
  if (s.android && $('qr-android').dataset.indirizzo !== s.android) {
    $('qr-android').dataset.indirizzo = s.android;
    $('qr-android').src = `android.svg?${encodeURIComponent(s.android)}`;
    $('passo-android').textContent = 'Inquadra il codice con il telefono o il tablet e apri l’indirizzo: l’app si scarica subito.';
  }

  $('indirizzo').hidden = s.indirizzi.length === 0;
  $('indirizzo-pc').textContent = s.indirizzi.join(' oppure ');

  $('dispositivi').replaceChildren(...s.dispositivi.map(d => {
    const li = crea('li', d.nome), togli = crea('button', 'Togli');
    togli.setAttribute('aria-label', `Togli ${d.nome}`);
    togli.onclick = () => chiedi('togli', { id: d.id });
    li.append(togli);
    return li;
  }));
  $('nessun-dispositivo').hidden = s.dispositivi.length > 0;
  $('avvio').checked = s.avvio;

  $('elenco').replaceChildren(...s.giochi.map(g => {
    const li = crea('li'), figura = crea('figure');
    if (g.locandina) {
      const img = crea('img');
      img.src = `locandine/${g.locandina}`;
      img.alt = '';
      figura.append(img);
    } else figura.append(crea('p', g.titolo));
    // Senza locandina il titolo è già nel riquadro.
    const nome = crea('p', g.locandina ? g.titolo : '');
    nome.append(crea('small', fonti[g.fonte]));
    li.append(figura, nome);
    if (g.fonte === 'manuale') li.append(comandi(g));
    return li;
  }));
  $('nessun-gioco').hidden = giochi > 0;
  $('launcher').replaceChildren(...s.launcher.map(l => {
    const li = crea('li', l.titolo);
    if (l.mio) li.append(comandi(l));
    return li;
  }));
  $('nessun-launcher').hidden = s.launcher.length > 0;
  $('steam').hidden = !s.steam.presente;
  if (s.steam.collegato) collegaSteam = false;
  $('steam-modulo').hidden = !collegaSteam;
  $('steam-mostra').hidden = s.steam.collegato || collegaSteam;
  $('steam-perche').hidden = s.steam.collegato;
  $('steam-scollega').hidden = !s.steam.collegato;
  $('steam-collega').disabled = s.steam.attesa;
  const detto = s.steam.attesa ? 'Un momento, chiedo a Steam.' : s.steam.problema ?? (!s.steam.collegato ? '' : s.steam.giochi === 1 ? 'Collegato: 1 gioco.' : `Collegato: ${s.steam.giochi} giochi.`);
  $('steam-stato').textContent = detto;
  $('steam-stato').hidden = !detto;
  if (s.steam.collegato) $('steam-chiave').value = '';
  $('problema-gioco').textContent = s.problemaGioco ?? '';
  $('problema-gioco').hidden = !s.problemaGioco;

  const r = s.richiesta;
  $('richiesta').hidden = !r;
  $('istruzioni').hidden = !!r;
  if (r) {
    $('chi').textContent = r.nome;
    $('cifre').textContent = `${r.codice.slice(0, 3)} ${r.codice.slice(3)}`;
  }
  noti ??= new Set(s.dispositivi.map(d => d.id));
  const nuovo = s.dispositivi.find(d => !noti.has(d.id));
  if (nuovo && pagina === 'aggiungi') {
    noti.add(nuovo.id);
    $('fatto').textContent = `${nuovo.nome} è collegato.`;
    $('fatto').hidden = false;
  }
}

document.addEventListener('click', e => {
  const b = e.target.closest('button');
  if (!b) return;
  if (b.dataset.vai) vai(b.dataset.vai);
  if (b.dataset.scheda) scheda(b.dataset.scheda);
  if ('copia' in b.dataset) {
    chiedi('copia', { testo: b.previousElementSibling.textContent });
    b.textContent = 'Copiato';
    setTimeout(() => b.textContent = 'Copia', 2000);
  }
});
$('prepara').onclick = () => chiedi('prepara');
$('apollo-password').onsubmit = e => {
  e.preventDefault();
  chiedi('apollo-entra', { nome: $('apollo-nome').value, password: $('apollo-segreta').value });
  $('apollo-segreta').value = '';
};
$('apollo-nuova').onclick = () => chiedi('apollo-nuova');
$('apollo-copia').onclick = e => {
  chiedi('apollo-copia');
  e.target.textContent = 'Copiata';
  setTimeout(() => e.target.textContent = 'Copia la password', 2000);
};
$('apollo-apri').onclick = () => chiedi('apollo-apri');
$('aggiorna').onclick = () => chiedi('aggiorna');
$('cerca').onclick = () => chiedi('cerca');
$('scegli').onclick = () => chiedi('scegli');
$('scegli-launcher').onclick = () => chiedi('scegli-launcher');
$('steam-mostra').onclick = () => { collegaSteam = true; disegna(); $('steam-chiave').focus(); };
$('steam-pagina').onclick = () => chiedi('steam-pagina');
$('steam-scollega').onclick = () => chiedi('steam-scollega');
$('steam-modulo').onsubmit = e => { e.preventDefault(); chiedi('steam-collega', { chiave: $('steam-chiave').value }); };
$('annulla').onclick = () => $('rinomina').hidden = true;
$('rinomina').onsubmit = e => {
  e.preventDefault();
  chiedi('rinomina', { id: inModifica, nome: $('nome-gioco').value });
  $('rinomina').hidden = true;
};
$('conferma').onclick = () => { chiedi('conferma', { id: stato.richiesta.id }); $('richiesta').hidden = true; };
$('rifiuta').onclick = () => chiedi('rifiuta', { id: stato.richiesta.id });
$('avvio').onchange = e => chiedi('avvio', { attivo: e.target.checked });

pc.addEventListener('message', e => { stato = e.data; disegna(); });
scheda('linux');
vai('pc');
chiedi('pronta');
