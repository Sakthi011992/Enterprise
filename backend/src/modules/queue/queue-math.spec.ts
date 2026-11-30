import {
  estimateWait,
  matchTable,
  nextSeqFrom,
  normalisePhone,
  parseReply,
  partyGroup,
  queueToken,
  shortName,
} from './queue-math';

describe('queueToken / nextSeqFrom', () => {
  it('pads to 3 digits and grows past them', () => {
    expect(queueToken(1)).toBe('W-001');
    expect(queueToken(14)).toBe('W-014');
    expect(queueToken(999)).toBe('W-999');
    expect(queueToken(1000)).toBe('W-1000');
  });

  it('is max + 1, 1 when empty, ignoring unparseable tokens', () => {
    expect(nextSeqFrom([])).toBe(1);
    expect(nextSeqFrom(['W-001', 'W-014', 'W-003'])).toBe(15);
    expect(nextSeqFrom(['junk', 'W-002'])).toBe(3);
    expect(nextSeqFrom(['junk'])).toBe(1);
  });
});

describe('partyGroup', () => {
  it.each([
    [1, 'A'],
    [2, 'A'],
    [3, 'B'],
    [4, 'B'],
    [5, 'C'],
    [30, 'C'],
  ])('%i -> %s', (n, g) => expect(partyGroup(n)).toBe(g));
});

describe('shortName', () => {
  it('shortens to first name and last initial', () => {
    expect(shortName('Rahul Sharma')).toBe('Rahul S.');
    expect(shortName('  sana   kapoor  ')).toBe('sana K.');
    expect(shortName('Anna Maria de Souza')).toBe('Anna S.');
  });
  it('keeps one word as is and handles empty', () => {
    expect(shortName('Vikram')).toBe('Vikram');
    expect(shortName('   ')).toBe('');
  });
  it('caps at 14 characters and trims the cut', () => {
    expect(shortName('Venkataraghavan')).toBe('Venkataraghava');
    expect(shortName('Venkataraghavan Iyer')).toBe('Venkataraghava');
    expect(shortName('Maximilian Rao')).toBe('Maximilian R.');
    expect(shortName('Maximilians Rao')).toBe('Maximilians R.');
    expect(shortName('Maximiliansx Rao')).toBe('Maximiliansx R');
    expect(shortName('Abcdefghijkl Rao')).toBe('Abcdefghijkl R');
    expect(shortName('Abcdefghijklm Rao')).toBe('Abcdefghijklm');
  });
});

describe('normalisePhone', () => {
  it('adds +91 to 10 digits and ignores separators', () => {
    expect(normalisePhone('9876543210')).toBe('+919876543210');
    expect(normalisePhone(' 98765-43210 ')).toBe('+919876543210');
    expect(normalisePhone('(98765) 43.210')).toBe('+919876543210');
  });
  it('uses another default country', () => {
    expect(normalisePhone('4155550123', '1')).toBe('+14155550123');
  });
  it('accepts + and 11 to 15 digits', () => {
    expect(normalisePhone('+91 98765 43210')).toBe('+919876543210');
    expect(normalisePhone('919876543210')).toBe('+919876543210');
    expect(normalisePhone('+441234567890')).toBe('+441234567890');
    expect(normalisePhone('+123456789012345')).toBe('+123456789012345');
  });
  it('rejects everything else', () => {
    expect(normalisePhone('')).toBeNull();
    expect(normalisePhone(undefined as any)).toBeNull();
    expect(normalisePhone('98765')).toBeNull();
    expect(normalisePhone('98765432')).toBeNull();
    expect(normalisePhone('+9876543210')).toBeNull(); // plus but only 10 digits
    expect(normalisePhone('+1234567890123456')).toBeNull(); // 16 digits
    expect(normalisePhone('1234567890123456')).toBeNull();
    expect(normalisePhone('abc9876543210')).toBeNull();
    expect(normalisePhone('09876543210')).toBeNull(); // leading 0
  });
});

describe('estimateWait', () => {
  const now = new Date('2026-11-28T21:00:00Z');
  const at = (min: number) => new Date(now.getTime() - min * 60_000);
  const base = { now, defaultMinutesPerParty: 8 };

  it('uses the default rate with fewer than 3 seatings', () => {
    expect(estimateWait({ ...base, aheadInGroup: 0, recentSeatings: [] })).toBe(10); // 8 -> 10
    expect(estimateWait({ ...base, aheadInGroup: 2, recentSeatings: [at(10), at(5)] })).toBe(25); // 24 -> 25
  });
  it('uses the observed interval with 3 or more seatings, in any order', () => {
    // seatings 60, 40, 20 min ago: 20 min apart
    expect(estimateWait({ ...base, aheadInGroup: 0, recentSeatings: [at(40), at(60), at(20)] })).toBe(20);
    expect(estimateWait({ ...base, aheadInGroup: 2, recentSeatings: [at(60), at(40), at(20)] })).toBe(60);
  });
  it('does not round up exact multiples of 5', () => {
    expect(estimateWait({ ...base, aheadInGroup: 0, recentSeatings: [], defaultMinutesPerParty: 5 })).toBe(5);
  });
  it('clamps to 5 minimum and 120 maximum', () => {
    expect(estimateWait({ ...base, aheadInGroup: 0, recentSeatings: [at(1), at(1), at(1)] })).toBe(5);
    expect(estimateWait({ ...base, aheadInGroup: 50, recentSeatings: [] })).toBe(120);
  });
});

describe('matchTable', () => {
  const t0 = new Date('2026-11-28T20:00:00Z');
  const mins = (n: number) => new Date(t0.getTime() + n * 60_000);
  const c = (id: string, partySize: number, areaId: string | null, createdAt: Date, status = 'WAITING') => ({
    id,
    partySize,
    areaId,
    createdAt,
    status,
  });
  const table = { seats: 4, areaId: 'roof' };

  it('returns null with no candidates', () => {
    expect(matchTable(table, [], 0.5)).toBeNull();
  });
  it('skips parties that are not WAITING', () => {
    expect(matchTable(table, [c('a', 4, null, t0, 'ON_HOLD'), c('b', 4, null, t0, 'CALLED')], 0.5)).toBeNull();
  });
  it('skips parties too big or too small for the table', () => {
    expect(matchTable(table, [c('big', 5, null, t0), c('small', 1, null, t0)], 0.5)).toBeNull();
    expect(matchTable(table, [c('two', 2, null, t0)], 0.5)).toBe('two'); // ceil(4 x 0.5) = 2
    expect(matchTable({ seats: 5, areaId: 'roof' }, [c('two', 2, null, t0)], 0.5)).toBeNull(); // ceil(2.5) = 3
  });
  it('skips parties that want another area', () => {
    expect(matchTable(table, [c('in', 4, 'indoor', t0)], 0.5)).toBeNull();
  });
  it('prefers the exact area over Any, even when the Any party waited longer', () => {
    expect(matchTable(table, [c('any', 4, null, t0), c('roof', 4, 'roof', mins(5))], 0.5)).toBe('roof');
  });
  it('then prefers the longest wait', () => {
    expect(matchTable(table, [c('late', 3, null, mins(5)), c('early', 3, null, t0)], 0.5)).toBe('early');
  });
  it('then prefers the larger party', () => {
    expect(matchTable(table, [c('two', 2, null, t0), c('four', 4, null, t0)], 0.5)).toBe('four');
  });
});

describe('parseReply', () => {
  it.each(['5 min', '5MIN', ' 5 Mins ', '5mins', 'late', 'LATE', '5', '5   min'])('%j is LATE', (t) =>
    expect(parseReply(t)).toBe('LATE'),
  );
  it.each(['cancel', ' Stop '])('%j is CANCEL', (t) => expect(parseReply(t)).toBe('CANCEL'));
  it.each(['status', 'Where', '?'])('%j is STATUS', (t) => expect(parseReply(t)).toBe('STATUS'));
  it.each(['hello', '', '10 min', 'cancel please'])('%j is UNKNOWN', (t) => expect(parseReply(t)).toBe('UNKNOWN'));
  it('handles a missing text', () => {
    expect(parseReply(undefined as any)).toBe('UNKNOWN');
  });
});
