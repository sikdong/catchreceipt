'use strict';

const byId = id => document.getElementById(id);
const unlock = byId('unlock');
const unlockButton = unlock.querySelector('button');
const tokenInput = byId('token');
const unlockError = byId('unlock-error');
const library = byId('library');
const lock = byId('lock');
const search = byId('search');
const grid = byId('grid');
const editor = byId('editor');
const form = byId('capture-form');
const file = byId('file');
const memo = byId('memo');
const preview = byId('preview');
const previewStatus = byId('preview-status');
const save = byId('save');
const close = byId('close');
const editError = byId('edit-error');
const api = new URL('../../api/captures', window.location.href);

let token = '';
let captures = [];
let cardImages = new AbortController();
let cardUrls = [];
let draft;

async function request(path = '', options = {}) {
  const headers = new Headers(options.headers);
  headers.set('Authorization', 'Bearer ' + token);
  const response = await fetch(api.href + path, {
    ...options, headers, cache: 'no-store', redirect: 'error', credentials: 'omit'
  });
  if (!response.ok) {
    const messages = {
      401: '접속 토큰을 확인해 주세요.',
      404: '이 캡처를 찾을 수 없어요.',
      413: '이미지가 너무 커요. 더 작은 이미지를 선택해 주세요.'
    };
    throw new Error(messages[response.status] || '서버에서 요청을 처리하지 못했어요.');
  }
  return response;
}

function message(error) {
  return error instanceof TypeError ? '서버에 연결할 수 없어요. 서버가 실행 중인지 확인해 주세요.' : error.message;
}

async function showImage(target, url) {
  target.src = url;
  await target.decode();
}

const visible = new IntersectionObserver(entries => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    visible.unobserve(entry.target);
    loadThumbnail(entry.target, cardImages.signal);
  }
}, { rootMargin: '160px' });

async function loadThumbnail(thumb, signal) {
  try {
    const response = await request('/' + thumb.dataset.id + '/image', { signal });
    const blob = await response.blob();
    if (signal.aborted) return;
    const url = URL.createObjectURL(blob);
    cardUrls.push(url);
    const image = document.createElement('img');
    image.alt = '';
    await showImage(image, url);
    if (!signal.aborted) thumb.replaceChildren(image);
  } catch {
    if (!signal.aborted) thumb.textContent = '미리보기 없음';
  }
}

function clearGrid() {
  visible.disconnect();
  cardImages.abort();
  cardImages = new AbortController();
  grid.replaceChildren();
  cardUrls.forEach(url => URL.revokeObjectURL(url));
  cardUrls = [];
}

function render() {
  const query = search.value.trim().toLocaleLowerCase('ko');
  const results = captures.filter(capture => capture.memo.toLocaleLowerCase('ko').includes(query));
  clearGrid();
  byId('count').textContent = query ? '검색 결과 ' + results.length + '개' : '캡처 ' + results.length + '개';
  byId('empty').hidden = results.length > 0;
  byId('empty-title').textContent = query ? '검색 결과가 없어요' : '저장한 캡처가 없어요';
  byId('empty-copy').textContent = query ? '다른 검색어로 찾아보세요.' : '캡처 추가를 눌러 사진과 메모를 저장해 보세요.';
  for (const capture of results) {
    const item = document.createElement('li');
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'card';
    button.addEventListener('click', () => openEditor(capture));
    const thumb = document.createElement('span');
    thumb.className = 'thumb';
    thumb.dataset.id = capture.id;
    thumb.setAttribute('aria-hidden', 'true');
    const label = document.createElement('span');
    label.className = 'card-text';
    label.textContent = capture.memo.trim() || '메모 없는 캡처';
    button.append(thumb, label);
    item.append(button);
    grid.append(item);
    visible.observe(thumb);
  }
}

unlock.addEventListener('submit', async event => {
  event.preventDefault();
  if (unlockButton.disabled) return;
  const candidate = tokenInput.value.trim();
  if (!/^[!-~]{24,}$/.test(candidate)) {
    unlockError.textContent = '서버에 설정한 24자 이상의 접속 토큰을 입력해 주세요.';
    return;
  }
  unlockError.textContent = '';
  unlockButton.disabled = true;
  token = candidate;
  try {
    captures = await (await request()).json();
    tokenInput.value = '';
    unlock.hidden = true;
    lock.hidden = false;
    library.hidden = false;
    render();
    search.focus();
  } catch (error) {
    token = '';
    unlockError.textContent = message(error);
  } finally {
    unlockButton.disabled = false;
  }
});

lock.addEventListener('click', () => {
  token = '';
  captures = [];
  search.value = '';
  clearGrid();
  library.hidden = true;
  lock.hidden = true;
  unlock.hidden = false;
  tokenInput.focus();
});
search.addEventListener('input', render);

function clearPreview(current) {
  preview.hidden = true;
  preview.removeAttribute('src');
  if (current.url) URL.revokeObjectURL(current.url);
  current.url = null;
}

async function openEditor(capture) {
  const current = { capture, controller: new AbortController(), saving: false };
  draft = current;
  form.reset();
  editError.textContent = '';
  previewStatus.textContent = capture ? '사진 불러오는 중…' : '';
  byId('editor-title').textContent = capture ? '캡처 상세' : '캡처 추가';
  byId('photo-field').hidden = Boolean(capture);
  file.required = !capture;
  memo.value = capture?.memo ?? '';
  editor.showModal();
  if (!capture) return;
  try {
    const response = await request('/' + capture.id + '/image', { signal: current.controller.signal });
    const blob = await response.blob();
    if (draft !== current) return;
    current.url = URL.createObjectURL(blob);
    await showImage(preview, current.url);
    if (draft !== current) return;
    preview.hidden = false;
    previewStatus.textContent = '';
  } catch {
    if (draft === current) previewStatus.textContent = '사진을 불러오지 못했어요.';
  }
}

byId('add').addEventListener('click', () => openEditor());
close.addEventListener('click', () => editor.close());
editor.addEventListener('cancel', event => {
  if (draft?.saving) event.preventDefault();
});
editor.addEventListener('close', () => {
  if (editor.open || !draft) return;
  draft.controller.abort();
  clearPreview(draft);
  draft = null;
});

file.addEventListener('change', async () => {
  if (!draft) return;
  const current = draft;
  clearPreview(current);
  editError.textContent = '';
  previewStatus.textContent = '';
  const selected = file.files[0];
  if (!selected) return;
  const url = URL.createObjectURL(selected);
  current.url = url;
  try {
    await showImage(preview, url);
    if (draft === current && current.url === url) preview.hidden = false;
  } catch {
    if (draft === current && current.url === url) {
      previewStatus.textContent = '이 사진을 열 수 없어요. 스크린샷이나 JPEG 파일을 선택해 주세요.';
    }
  }
});

async function asJpeg(selected) {
  const url = URL.createObjectURL(selected);
  try {
    const image = new Image();
    try {
      await showImage(image, url);
    } catch {
      throw new Error('이 사진을 열 수 없어요. 스크린샷이나 JPEG 파일을 선택해 주세요.');
    }
    const scale = Math.min(1, 4000 / Math.max(image.naturalWidth, image.naturalHeight));
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(image.naturalWidth * scale));
    canvas.height = Math.max(1, Math.round(image.naturalHeight * scale));
    const context = canvas.getContext('2d', { alpha: false });
    context.fillStyle = 'white';
    context.fillRect(0, 0, canvas.width, canvas.height);
    context.drawImage(image, 0, 0, canvas.width, canvas.height);
    const blob = await new Promise(resolve => canvas.toBlob(resolve, 'image/jpeg', .92));
    if (!blob || blob.type !== 'image/jpeg' || blob.size > 16 * 1024 * 1024) {
      throw new Error('사진을 저장할 수 없어요. 더 작은 이미지를 선택해 주세요.');
    }
    return blob;
  } finally {
    URL.revokeObjectURL(url);
  }
}

function newId() {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  const hex = Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
  return [hex.slice(0, 8), hex.slice(8, 12), hex.slice(12, 16), hex.slice(16, 20), hex.slice(20)].join('-');
}

form.addEventListener('submit', async event => {
  event.preventDefault();
  const current = draft;
  if (!current || current.saving) return;
  const selected = file.files[0];
  const text = memo.value;
  current.saving = true;
  save.disabled = close.disabled = file.disabled = memo.disabled = true;
  save.textContent = '저장 중…';
  editError.textContent = '';
  try {
    if (current.capture) {
      await request('/' + current.capture.id, {
        method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ memo: text })
      });
      current.capture.memo = text;
    } else {
      current.id ??= newId();
      const data = new FormData();
      data.set('memo', text);
      data.set('image', await asJpeg(selected), 'capture.jpg');
      await request('/' + current.id, { method: 'POST', body: data });
      captures.unshift({ id: current.id, memo: text });
      search.value = '';
    }
    editor.close();
    render();
    search.focus();
  } catch (error) {
    editError.textContent = message(error);
  } finally {
    current.saving = false;
    save.disabled = close.disabled = file.disabled = memo.disabled = false;
    save.textContent = '저장';
  }
});
