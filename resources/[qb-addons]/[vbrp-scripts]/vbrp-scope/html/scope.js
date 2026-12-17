(function () {
    var $ = function (id) { return document.getElementById(id); };
    var scope = $('scope');
    window.addEventListener('message', function (e) {
        var d = e.data;
        if (!d) return;
        if (d.action === 'show') {
            $('label').textContent = String(d.label || 'SCOPE').slice(0, 40);
            scope.classList.remove('hidden');
        } else if (d.action === 'hide') {
            scope.classList.add('hidden');
        } else if (d.action === 'update') {
            $('zoom').textContent = (Math.round(d.zoom * 10) / 10) + 'x';
            $('bar').style.transform = 'scaleX(' + Math.max(0, Math.min(1, d.breath)) + ')';
            document.querySelector('.breath').classList.toggle('hold', !!d.holding);
        }
    });
})();