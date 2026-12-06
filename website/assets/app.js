(function () {
  // Segmented control tabs in macOS window
  var segButtons = document.querySelectorAll('.seg-btn[data-tab]');
  var panels = document.querySelectorAll('.detail-panel[data-panel]');

  segButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      var target = btn.getAttribute('data-tab');
      segButtons.forEach(function (b) {
        b.classList.remove('active');
        b.setAttribute('aria-selected', 'false');
      });
      panels.forEach(function (p) {
        p.classList.remove('active');
      });
      btn.classList.add('active');
      btn.setAttribute('aria-selected', 'true');
      var panel = document.querySelector('.detail-panel[data-panel="' + target + '"]');
      if (panel) panel.classList.add('active');
    });
  });

  // Interactive macOS symlink toggle switches in preview
  var switches = document.querySelectorAll('.switch-row.interactive');
  var statusReadout = document.getElementById('live-lstat-readout');

  switches.forEach(function (row) {
    row.addEventListener('click', function () {
      var isOn = row.getAttribute('data-state') === 'on';
      var nextState = isOn ? 'off' : 'on';
      row.setAttribute('data-state', nextState);
      row.setAttribute('aria-checked', nextState === 'on' ? 'true' : 'false');

      var agentPath = row.getAttribute('data-path') || '~/.agents/skills/find-skills';
      if (statusReadout) {
        if (nextState === 'on') {
          statusReadout.textContent = 'lstat(' + agentPath + ') -> S_IFLNK -> ~/skills/agents/find-skills';
        } else {
          statusReadout.textContent = 'unlink(' + agentPath + ') · S_IFLNK verified · source intact';
        }
      }
    });
  });

  // Copy buttons
  var copyButtons = document.querySelectorAll('.copy-btn[data-copy-target]');
  copyButtons.forEach(function (btn) {
    btn.addEventListener('click', function () {
      var targetId = btn.getAttribute('data-copy-target');
      var el = document.getElementById(targetId);
      if (!el) return;
      var text = el.textContent.trim();
      var original = btn.getAttribute('data-label') || btn.textContent;
      var copiedLabel = btn.getAttribute('data-copied') || 'Copied';

      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(function () {
          btn.textContent = copiedLabel;
          setTimeout(function () {
            btn.textContent = original;
          }, 1800);
        });
      }
    });
  });

  // Subtle cursor-following spotlight on Bento cards and Agent cells
  var spotlightTargets = document.querySelectorAll('.bento-card, .hairline-cell');
  spotlightTargets.forEach(function (el) {
    el.addEventListener('pointermove', function (e) {
      var rect = el.getBoundingClientRect();
      el.style.setProperty('--mx', (e.clientX - rect.left) + 'px');
      el.style.setProperty('--my', (e.clientY - rect.top) + 'px');
    });
  });

  // Scroll-triggered staggered reveal via IntersectionObserver
  var revealTargets = document.querySelectorAll(
    '.section-head, .bento-card, .hairline-cell, .table-wrap, .terminal-card, .faq-item'
  );

  var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if ('IntersectionObserver' in window && !reduceMotion) {
    revealTargets.forEach(function (el, idx) {
      el.classList.add('reveal');
      var delay = (idx % 4) * 55;
      el.style.transitionDelay = delay + 'ms';
    });

    var observer = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            observer.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.08, rootMargin: '0px 0px -40px 0px' }
    );

    revealTargets.forEach(function (el) {
      observer.observe(el);
    });
  }
})();
