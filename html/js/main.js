'use strict';

const ui = {
    activeGame: null,
    startTimer: null,
    endTimer: null,
    gameTimer: null,
    interval: null,
    completed: false
};

const games = ['path', 'spot', 'math'];
const statusScreen = document.getElementById('status-screen');
const statusIcon = document.getElementById('status-icon');
const statusText = document.getElementById('status-text');

const messages = {
    path: {
        start: 'Установяване на връзка със системата…',
        success: 'Връзката е успешна. Достъпът е разрешен.',
        time: 'Времето изтече. Връзката е прекъсната.',
        error: 'Допусна прекалено много грешки.'
    },
    spot: {
        start: 'Декриптиране на защитените файлове…',
        success: 'Файловете са успешно декриптирани.',
        time: 'Времето за декриптиране изтече.',
        error: 'Декриптирането беше прекъснато.'
    },
    math: {
        start: 'Заобикаляне на защитната стена…',
        success: 'Защитната стена е преодоляна.',
        time: 'Времето за достъп изтече.',
        error: 'Въведеното решение е неправилно.'
    }
};

function clampNumber(value, minimum, maximum, fallback) {
    const number = Number(value);
    return Number.isFinite(number) ? Math.min(maximum, Math.max(minimum, number)) : fallback;
}

function oddNumber(value, minimum, maximum, fallback) {
    let number = Math.round(clampNumber(value, minimum, maximum, fallback));
    if (number % 2 === 0) number += number < maximum ? 1 : -1;
    return number;
}

function show(element) {
    element.classList.remove('hidden');
}

function hide(element) {
    element.classList.add('hidden');
}

function clearRuntime() {
    clearTimeout(ui.startTimer);
    clearTimeout(ui.endTimer);
    clearTimeout(ui.gameTimer);
    clearInterval(ui.interval);
    ui.startTimer = null;
    ui.endTimer = null;
    ui.gameTimer = null;
    ui.interval = null;
    document.querySelectorAll('.timer-fill').forEach((timer) => timer.classList.remove('running'));
}

function hideEverything() {
    hide(statusScreen);
    games.forEach((game) => hide(document.getElementById(`${game}-game`)));
}

function showStatus(game, type) {
    hideEverything();
    statusIcon.className = 'status-icon';
    if (type === 'success') statusIcon.classList.add('success');
    if (type === 'time' || type === 'error') statusIcon.classList.add('failure');
    statusText.textContent = messages[game][type];
    show(statusScreen);
}

function startBar(id, duration, onFinish) {
    const bar = document.getElementById(id);
    bar.classList.remove('running');
    bar.style.setProperty('--duration', `${duration}ms`);
    void bar.offsetWidth;
    bar.classList.add('running');
    ui.gameTimer = setTimeout(onFinish, duration);
}

async function sendResult(success) {
    const resourceName = typeof GetParentResourceName === 'function'
        ? GetParentResourceName()
        : 'jd-carstealing';
    try {
        await fetch(`https://${resourceName}/endGame`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify({ success: success === true })
        });
    } catch (_) {
        // NUI callback errors must not leave the interface visible.
    }
}

function resetCurrentGame() {
    clearRuntime();
    hideEverything();
    resetPath();
    resetSpot();
    resetMath();
    ui.activeGame = null;
    ui.completed = false;
    document.body.classList.remove('nui-visible');
    document.body.classList.add('nui-hidden');
}

function finishGame(success, reason = 'error') {
    if (!ui.activeGame || ui.completed) return;
    ui.completed = true;
    const game = ui.activeGame;
    ui.activeGame = null;
    clearRuntime();
    showStatus(game, success ? 'success' : reason);
    ui.endTimer = setTimeout(async () => {
        await sendResult(success);
        resetCurrentGame();
    }, 1800);
}

function beginGame(game, settings = {}) {
    if (ui.activeGame || ui.completed || !games.includes(game)) return;
    document.body.classList.remove('nui-hidden');
    document.body.classList.add('nui-visible');
    ui.activeGame = game;
    ui.completed = false;
    showStatus(game, 'start');
    ui.startTimer = setTimeout(() => {
        if (ui.activeGame !== game || ui.completed) return;
        hide(statusScreen);
        if (game === 'path') startPath(settings);
        if (game === 'spot') startSpot(settings);
        if (game === 'math') startMath(settings);
    }, 1800);
}

window.addEventListener('message', ({ data }) => {
    if (!data) return;
    if (data.action === 'forceClose') {
        resetCurrentGame();
        return;
    }
    if (data.action !== 'startGame') return;
    beginGame(String(data.game || ''), data.settings && typeof data.settings === 'object' ? data.settings : {});
});

window.addEventListener('DOMContentLoaded', () => {
    resetCurrentGame();
});

window.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && ui.activeGame) {
        event.preventDefault();
        sendResult(false);
        resetCurrentGame();
    }
});

// PATH GAME
const pathState = { size: 19, lives: 3, errors: 0, x: 1, y: 1, route: new Set() };
const pathGrid = document.getElementById('path-grid');

function pathKey(x, y) {
    return `${x}:${y}`;
}

function buildGuaranteedPath(size) {
    const route = new Set();
    let x = Math.ceil(size / 2);
    route.add(pathKey(x, 1));
    for (let y = 2; y <= size; y += 1) {
        const movement = Math.floor(Math.random() * 5) - 2;
        const targetX = Math.min(size, Math.max(1, x + movement));
        const step = targetX >= x ? 1 : -1;
        for (let horizontal = x; horizontal !== targetX; horizontal += step) {
            route.add(pathKey(horizontal, y - 1));
        }
        route.add(pathKey(targetX, y - 1));
        route.add(pathKey(targetX, y));
        x = targetX;
    }
    return route;
}

function renderPathPlayer(error = false) {
    pathGrid.querySelectorAll('.player, .error').forEach((cell) => cell.classList.remove('player', 'error'));
    const cell = pathGrid.querySelector(`[data-x="${pathState.x}"][data-y="${pathState.y}"]`);
    if (cell) cell.classList.add(error ? 'error' : 'player');
}

function movePath(dx, dy) {
    if (ui.activeGame !== 'path' || ui.completed) return;
    const nextX = Math.min(pathState.size, Math.max(1, pathState.x + dx));
    const nextY = Math.min(pathState.size, Math.max(1, pathState.y + dy));
    if (nextX === pathState.x && nextY === pathState.y) return;
    pathState.x = nextX;
    pathState.y = nextY;
    const onRoute = pathState.route.has(pathKey(nextX, nextY));
    if (!onRoute) pathState.errors += 1;
    renderPathPlayer(!onRoute);
    if (pathState.y === pathState.size && onRoute) finishGame(true);
    else if (pathState.errors >= pathState.lives) finishGame(false, 'error');
}

function startPath(settings) {
    pathState.size = oddNumber(settings.gridSize, 5, 31, 19);
    pathState.lives = Math.round(clampNumber(settings.lives, 1, 10, 3));
    pathState.errors = 0;
    pathState.x = Math.ceil(pathState.size / 2);
    pathState.y = 1;
    pathState.route = buildGuaranteedPath(pathState.size);
    pathGrid.replaceChildren();
    pathGrid.style.gridTemplateColumns = `repeat(${pathState.size}, 1fr)`;
    pathGrid.style.gridTemplateRows = `repeat(${pathState.size}, 1fr)`;
    const fragment = document.createDocumentFragment();
    for (let y = pathState.size; y >= 1; y -= 1) {
        for (let x = 1; x <= pathState.size; x += 1) {
            const cell = document.createElement('div');
            cell.className = `path-cell${pathState.route.has(pathKey(x, y)) ? ' route' : ''}`;
            cell.dataset.x = x;
            cell.dataset.y = y;
            fragment.appendChild(cell);
        }
    }
    pathGrid.appendChild(fragment);
    renderPathPlayer();
    show(document.getElementById('path-game'));
    startBar('path-timer', clampNumber(settings.timeLimit, 3000, 300000, 10000), () => finishGame(false, 'time'));
}

function resetPath() {
    pathGrid.replaceChildren();
    pathState.route.clear();
    pathState.errors = 0;
}

window.addEventListener('keydown', (event) => {
    if (ui.activeGame !== 'path') return;
    const moves = {
        ArrowUp: [0, 1], w: [0, 1], W: [0, 1],
        ArrowDown: [0, -1], s: [0, -1], S: [0, -1],
        ArrowLeft: [-1, 0], a: [-1, 0], A: [-1, 0],
        ArrowRight: [1, 0], d: [1, 0], D: [1, 0]
    };
    const move = moves[event.key];
    if (!move) return;
    event.preventDefault();
    movePath(move[0], move[1]);
});

// SPOT GAME
const characterSets = {
    numeric: [...'0123456789'],
    alphabet: [...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'],
    alphanumeric: [...'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'],
    greek: [...'ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩ'],
    runes: [...'ᚠᚥᚧᚨᚩᚬᚭᚻᛐᛑᛒᛓᛔᛕᛖᛗᛘᛙᛚᛛᛜᛝᛞᛟᛤ']
};
const spotState = { size: 6, required: 10, score: 0, targetIndex: 0, target: 'A', chars: characterSets.alphabet, locked: false };
const spotGrid = document.getElementById('spot-grid');
const spotTarget = document.getElementById('spot-target');

function randomDifferentChar(excluded) {
    const candidates = spotState.chars.filter((character) => character !== excluded);
    return candidates[Math.floor(Math.random() * candidates.length)] || '?';
}

function placeSpotTarget() {
    const count = spotState.size * spotState.size;
    let next = Math.floor(Math.random() * count);
    if (count > 1) while (next === spotState.targetIndex) next = Math.floor(Math.random() * count);
    spotState.targetIndex = next;
    spotGrid.querySelectorAll('.spot-cell').forEach((cell, index) => {
        cell.textContent = index === next ? spotState.target : randomDifferentChar(spotState.target);
    });
}

function startSpot(settings) {
    spotState.size = Math.round(clampNumber(settings.gridSize, 2, 10, 6));
    spotState.required = Math.round(clampNumber(settings.required, 1, 50, 10));
    spotState.score = 0;
    spotState.locked = false;
    spotState.chars = characterSets[settings.charSet] || characterSets.alphabet;
    spotState.target = spotState.chars[Math.floor(Math.random() * spotState.chars.length)];
    spotTarget.textContent = spotState.target;
    spotGrid.replaceChildren();
    spotGrid.style.gridTemplateColumns = `repeat(${spotState.size}, 1fr)`;
    spotGrid.style.gridTemplateRows = `repeat(${spotState.size}, 1fr)`;
    const fragment = document.createDocumentFragment();
    for (let index = 0; index < spotState.size * spotState.size; index += 1) {
        const cell = document.createElement('button');
        cell.type = 'button';
        cell.className = 'spot-cell';
        cell.dataset.index = index;
        fragment.appendChild(cell);
    }
    spotGrid.appendChild(fragment);
    placeSpotTarget();
    show(document.getElementById('spot-game'));
    const duration = clampNumber(settings.timeLimit, 2000, 300000, 8000);
    startBar('spot-timer', duration, () => finishGame(false, 'time'));
    ui.interval = setInterval(() => {
        if (ui.activeGame !== 'spot' || spotState.locked) return;
        const cells = spotGrid.querySelectorAll('.spot-cell');
        const index = Math.floor(Math.random() * cells.length);
        if (index !== spotState.targetIndex) cells[index].textContent = randomDifferentChar(spotState.target);
    }, 140);
}

spotGrid.addEventListener('click', (event) => {
    const cell = event.target.closest('.spot-cell');
    if (!cell || ui.activeGame !== 'spot' || spotState.locked) return;
    if (Number(cell.dataset.index) !== spotState.targetIndex) return;
    spotState.locked = true;
    spotState.score += 1;
    if (spotState.score >= spotState.required) {
        finishGame(true);
        return;
    }
    placeSpotTarget();
    spotState.locked = false;
});

function resetSpot() {
    spotGrid.replaceChildren();
    spotState.score = 0;
    spotState.locked = false;
}

// MATH GAME
const mathState = { solution: [], rowSums: [], columnSums: [] };
const mathGrid = document.getElementById('math-grid');

function shuffledNumbers() {
    const numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9];
    for (let index = numbers.length - 1; index > 0; index -= 1) {
        const swap = Math.floor(Math.random() * (index + 1));
        [numbers[index], numbers[swap]] = [numbers[swap], numbers[index]];
    }
    return numbers;
}

function buildMathBoard() {
    mathGrid.replaceChildren();
    const corner = document.createElement('div');
    corner.className = 'math-corner';
    mathGrid.appendChild(corner);
    mathState.columnSums.forEach((sum) => {
        const answer = document.createElement('div');
        answer.className = 'math-sum';
        answer.textContent = sum;
        mathGrid.appendChild(answer);
    });
    for (let row = 0; row < 3; row += 1) {
        const rowSum = document.createElement('div');
        rowSum.className = 'math-sum';
        rowSum.textContent = mathState.rowSums[row];
        mathGrid.appendChild(rowSum);
        for (let column = 0; column < 3; column += 1) {
            const input = document.createElement('input');
            input.className = 'math-input';
            input.type = 'number';
            input.inputMode = 'numeric';
            input.min = '1';
            input.max = '9';
            input.dataset.index = row * 3 + column;
            mathGrid.appendChild(input);
        }
    }
}

function startMath(settings) {
    mathState.solution = shuffledNumbers();
    mathState.rowSums = [0, 1, 2].map((row) => mathState.solution.slice(row * 3, row * 3 + 3).reduce((a, b) => a + b, 0));
    mathState.columnSums = [0, 1, 2].map((column) => mathState.solution[column] + mathState.solution[column + 3] + mathState.solution[column + 6]);
    buildMathBoard();
    show(document.getElementById('math-game'));
    startBar('math-timer', clampNumber(settings.timeLimit, 5000, 300000, 300000), () => finishGame(false, 'time'));
}

document.getElementById('math-clear').addEventListener('click', () => {
    mathGrid.querySelectorAll('input').forEach((input) => { input.value = ''; });
});

document.getElementById('math-submit').addEventListener('click', () => {
    if (ui.activeGame !== 'math') return;
    const values = [...mathGrid.querySelectorAll('input')].map((input) => Number(input.value));
    const validNumbers = values.length === 9 && values.every((value) => Number.isInteger(value) && value >= 1 && value <= 9);
    const unique = new Set(values).size === 9;
    const rowsMatch = [0, 1, 2].every((row) => values.slice(row * 3, row * 3 + 3).reduce((a, b) => a + b, 0) === mathState.rowSums[row]);
    const columnsMatch = [0, 1, 2].every((column) => values[column] + values[column + 3] + values[column + 6] === mathState.columnSums[column]);
    finishGame(validNumbers && unique && rowsMatch && columnsMatch, 'error');
});

function resetMath() {
    mathGrid.replaceChildren();
    mathState.solution = [];
    mathState.rowSums = [];
    mathState.columnSums = [];
}
