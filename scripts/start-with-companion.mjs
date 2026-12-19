import { spawn } from "node:child_process";
import { readFile, access } from "node:fs/promises";
import { constants as fsConstants } from "node:fs";
import { createConnection } from "node:net";
import { delimiter, dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const envFile = await readFile(resolve(root, ".env"), "utf8").catch(() => "");
const fileEnv = Object.fromEntries(envFile.split(/\r?\n/).flatMap((line) => {
  const match = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/);
  if (!match || match[1].startsWith("#")) return [];
  let value = match[2];
  if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) value = value.slice(1, -1);
  return [[match[1], value]];
}));
const env = { ...fileEnv, ...process.env };
const children = new Set();
let stopping = false;

function start(command, args, options = {}) {
  const child = spawn(command, args, { cwd: root, env: { ...env, ...options.env }, stdio: "inherit", ...options });
  children.add(child);
  child.once("exit", () => children.delete(child));
  child.once("error", (error) => console.warn("[Flux] Could not start " + command + ": " + error.message));
  return child;
}
function stopChildren(signal = "SIGTERM") {
  for (const child of children) if (child.exitCode === null && child.signalCode === null) child.kill(signal);
}
function waitForSocket(path, timeoutMs = 1800) {
  return new Promise((done) => {
    const started = Date.now();
    const probe = () => {
      const socket = createConnection(path);
      socket.once("connect", () => { socket.destroy(); done(true); });
      socket.once("error", () => {
        socket.destroy();
        if (Date.now() - started >= timeoutMs) done(false);
        else setTimeout(probe, 100);
      });
    };
    probe();
  });
}

if (process.platform === "linux" && env.WAYLAND_DISPLAY && env.DESKTOP_COMPANION_SECRET) {
  const pathDirs = (env.PATH ?? "").split(delimiter).filter(Boolean);
  const hasExecutable = async (name) => {
    for (const dir of pathDirs) {
      try { await access(resolve(dir, name), fsConstants.X_OK); return true; } catch {}
    }
    return false;
  };
  const [hasGrim, hasYdotool, hasDaemon] = await Promise.all([
    hasExecutable("grim"), hasExecutable("ydotool"), hasExecutable("ydotoold"),
  ]);
  if (hasGrim && hasYdotool && hasDaemon) {
    const socketPath = resolve(env.XDG_RUNTIME_DIR || "/tmp", "nightjar-ydotool.sock");
    const daemon = start("ydotoold", ["--socket-path=" + socketPath, "--socket-perm=0600"], {
      env: { YDOTOOL_SOCKET: socketPath }, stdio: "ignore",
    });
    if (await waitForSocket(socketPath)) {
      start("python3", [resolve(root, "desktop-companion/companion.py")], {
        env: { YDOTOOL_SOCKET: socketPath },
      });
      console.info("[Flux] Local desktop companion started automatically.");
    } else {
      console.warn("[Flux] ydotoold did not become ready; Flux will start without desktop input control.");
      daemon.kill();
    }
  } else {
    console.warn("[Flux] Desktop companion skipped: install grim and ydotool, including ydotoold, then run npm run companion:setup.");
  }
} else if (process.platform === "linux" && env.WAYLAND_DISPLAY && !env.DESKTOP_COMPANION_SECRET) {
  console.info("[Flux] Desktop companion is not configured. Run npm run companion:setup once, then restart Flux.");
}

const serverArgs = process.argv.includes("--watch-server") ? ["--watch", resolve(root, "server.js")] : [resolve(root, "server.js")];
const server = start(process.execPath, serverArgs);
server.once("exit", (code, signal) => {
  if (stopping) return;
  stopping = true;
  stopChildren();
  process.exitCode = code ?? (signal ? 1 : 0);
});
for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    if (stopping) return;
    stopping = true;
    stopChildren(signal);
    setTimeout(() => process.exit(signal === "SIGINT" ? 130 : 143), 250);
  });
}
