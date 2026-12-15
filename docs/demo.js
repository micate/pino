const panel = document.querySelector('aside');
const toggle = document.querySelector('#toggle');
const tasks = document.querySelector('#tasks');
const statusLine = document.querySelector('[role=status]');
let collapse, notice;

function expand(open) {
  clearTimeout(collapse);
  panel.classList.toggle('open', open);
  toggle.setAttribute('aria-expanded', String(open));
  tasks.inert = !open;
}

panel.addEventListener('pointerenter', event => {
  if (event.pointerType === 'mouse') expand(true);
});
panel.addEventListener('pointerleave', event => {
  if (event.pointerType === 'mouse') collapse = setTimeout(() => expand(false), 240);
});
toggle.onclick = () => expand(tasks.inert);
document.addEventListener('pointerdown', event => {
  if (!panel.contains(event.target)) expand(false);
});
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !tasks.inert) {
    expand(false);
    toggle.focus({preventScroll:true});
  }
});
panel.onfocusout = event => {
  if (event.relatedTarget && !panel.contains(event.relatedTarget)) expand(false);
};
function notify(message) {
  clearTimeout(notice);
  statusLine.textContent = message;
  notice = setTimeout(() => statusLine.textContent = '', 2600);
}
function markRead() {
  panel.classList.add('read');
  tasks.querySelector('.cursor').inert = true;
  toggle.focus({preventScroll:true});
  notify('演示任务已标为已读');
}
document.querySelector('#read').onclick = markRead;
const actions = [
  () => notify('示例任务 · 在项目终端用 claude --resume 恢复会话'),
  () => notify('示例任务 · 在 Pino 中点击可返回 Codex 对话'),
  () => notify('示例任务 · 在 Pino 中点击可复制 Cursor 会话 ID')
];
panel.querySelectorAll('.row').forEach((row, index) => {
  row.onclick = actions[index];
  toggle.children[index].onclick = event => {
    if (event.pointerType === 'touch' || tasks.inert) return;
    event.stopPropagation();
    actions[index]();
  };
});

const choices = document.querySelectorAll('.chooser button');
const samples = document.querySelectorAll('.sample');
const captions = document.querySelectorAll('.copy p');
choices.forEach((button, index) => {
  button.addEventListener('click', () => {
    choices.forEach((choice, position) => {
      const selected = position === index;
      choice.setAttribute('aria-pressed', String(selected));
      samples[position].hidden = !selected;
      captions[position].hidden = !selected;
    });
  });
});

if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const observer = new IntersectionObserver(entries => {
    for (const {target, isIntersecting} of entries) {
      if (!isIntersecting) continue;
      target.classList.add('arrived');
      observer.unobserve(target);
    }
  }, {rootMargin:'0px 0px 32px'});
  document.querySelectorAll('.reveal').forEach(element => {
    observer.observe(element);
  });
}
