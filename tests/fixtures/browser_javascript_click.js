var count = 0;
var out = document.getElementById('out');
var run = document.getElementById('run');
var small = matchMedia('(width = 620px) and (height < 400px)');
var computed = typeof getComputedStyle === 'function' ? getComputedStyle(out) : null;
out.textContent = 'Ready🙂';
run.addEventListener('click', function(e){e.preventDefault(); throw new Error('listener error');});
function removed() { count += 100; }
function increment() {
    for (var i = 0; i < 8; i++) {
        if (!CSS.supports('color', 'green') || CSS.supports('display', 'inline-grid')) throw new Error('CSS click');
    }
    var narrow = small.matches;
    if (computed && computed.color !== (narrow ? 'rgb(34, 85, 119)' : 'rgb(0, 0, 0)')) throw new Error('Stale computed style');
    count++;
    out.textContent = 'Нажатий: ' + count + (narrow ? ' Small' : '') + '🙂';
}
run.addEventListener('click', removed);
run.addEventListener('click', increment);
run.removeEventListener('click', removed);
run.addEventListener('click', increment);
document.getElementById('hang').onclick = function() { out.textContent = 'Partial'; while (true) {} };
