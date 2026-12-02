(function (global) {
    const loadListeners = [];
    global.self = global.parent = global;
    global.addEventListener = (type, listener) => {
        if (type === 'load') loadListeners.push(listener);
    };
    global.setTimeout = (callback, delay) => {
        if (delay !== 0) throw new Error('The CSS API diagnostic does not implement timers');
        Promise.resolve().then(callback);
    };
    document.getElementsByTagName = () => [];
    global.voltWptLoad = () => {
        for (const listener of loadListeners) listener({type: 'load'});
    };
})(globalThis);
