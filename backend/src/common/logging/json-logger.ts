import { LoggerService } from '@nestjs/common';
import { redactObject } from './redact';

export type LogLevel = 'debug' | 'log' | 'warn' | 'error';
const ORDER: Record<LogLevel, number> = { debug: 0, log: 1, warn: 2, error: 3 };
const LEVEL_NAMES: Record<LogLevel, string> = { debug: 'debug', log: 'info', warn: 'warn', error: 'error' };

/** LOG_LEVEL: debug | info | warn | error (default info). */
export function parseLogLevel(raw: string | undefined): LogLevel {
  switch ((raw ?? '').toLowerCase()) {
    case 'debug':
    case 'verbose':
      return 'debug';
    case 'warn':
      return 'warn';
    case 'error':
      return 'error';
    default:
      return 'log';
  }
}

/**
 * Nest LoggerService that writes one JSON object per line to stdout (stderr for errors), ready for Promtail/Loki.
 * Every line goes through `redactObject`, so a stray phone, e-mail, card or token in a message never leaves the
 * process unmasked.
 */
export class JsonLogger implements LoggerService {
  constructor(
    private readonly level: LogLevel = parseLogLevel(process.env.LOG_LEVEL),
    private readonly write: (line: string, isError: boolean) => void = (line, isError) => {
      (isError ? process.stderr : process.stdout).write(line + '\n');
    },
    private readonly now: () => Date = () => new Date(),
  ) {}

  log(message: unknown, ...rest: unknown[]): void {
    this.emit('log', message, rest);
  }
  error(message: unknown, ...rest: unknown[]): void {
    this.emit('error', message, rest);
  }
  warn(message: unknown, ...rest: unknown[]): void {
    this.emit('warn', message, rest);
  }
  debug(message: unknown, ...rest: unknown[]): void {
    this.emit('debug', message, rest);
  }
  verbose(message: unknown, ...rest: unknown[]): void {
    this.emit('debug', message, rest);
  }

  /** A structured line (the request middleware uses this): `fields` are merged into the object. */
  line(level: LogLevel, msg: string, fields: Record<string, unknown> = {}): void {
    if (ORDER[level] < ORDER[this.level]) return;
    const body = redactObject({ level: LEVEL_NAMES[level], time: this.now().toISOString(), msg, ...fields });
    this.write(JSON.stringify(body), level === 'error');
  }

  private emit(level: LogLevel, message: unknown, rest: unknown[]): void {
    if (ORDER[level] < ORDER[this.level]) return;
    // Nest passes the context (class name) as the last string argument; errors also pass a stack before it.
    const strings = rest.filter((r): r is string => typeof r === 'string');
    const context = strings.length ? strings[strings.length - 1] : undefined;
    const stack = level === 'error' && strings.length > 1 ? strings[0] : undefined;
    const text = message instanceof Error ? message.message : typeof message === 'string' ? message : safeJson(message);
    this.line(level, text, {
      ...(context ? { ctx: context } : {}),
      ...(stack ? { stack } : message instanceof Error && message.stack ? { stack: message.stack } : {}),
    });
  }
}

function safeJson(v: unknown): string {
  try {
    return JSON.stringify(v) ?? String(v);
  } catch {
    return String(v);
  }
}
