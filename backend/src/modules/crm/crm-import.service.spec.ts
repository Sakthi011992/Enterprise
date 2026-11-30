import { CrmImportService } from './crm-import.service';
import { auth, cfg, codeOf, customer, FakeCrmRepo } from './crm-test-kit';

function setup() {
  const repo = new FakeCrmRepo();
  const config: any = { get: jest.fn(async () => cfg()) };
  return { repo, svc: new CrmImportService(repo as any, config) };
}
const file = (text: string) => ({ buffer: Buffer.from(text, 'utf8') });

describe('CrmImportService', () => {
  it('exit test 10: 3 rows, one bad phone: 2 created, 1 error with its file row', async () => {
    const { svc, repo } = setup();
    const csv = [
      'name,mobile,email,birthday,whatsapp_consent,sms_consent,email_consent',
      'Anita P,98765 43220,anita@example.in,22-11,yes,,',
      'Rahul S,12345,,,,,',
      '"Meera, K",9876543222,,1991-03-04,1,1,0',
    ].join('\n');
    const r = await svc.import(file(csv), auth);
    expect(r).toEqual({ created: 2, updated: 0, errors: [{ row: 3, code: 'PHONE_INVALID' }] });
    const anita = repo.customers.find((c) => c.name === 'Anita P');
    expect(anita).toMatchObject({ phoneE164: '+919876543220', email: 'anita@example.in', source: 'IMPORT', consentWhatsapp: true, consentSms: false, tierKey: 'MEMBER' });
    expect(anita.birthday.toISOString().slice(0, 10)).toBe('2000-11-22');
    expect(repo.customers.find((c) => c.name === 'Meera, K')).toMatchObject({ consentSms: true, consentEmail: false });
  });

  it('for an existing phone only the empty fields are filled; names and consent are untouched', async () => {
    const { svc, repo } = setup();
    const existing = customer({ name: 'Anita Pillai', phoneE164: '+919876543220', email: 'keep@x.in', consentWhatsapp: false });
    repo.customers.push(existing);
    const r = await svc.import(file('name,mobile,email,birthday,whatsapp_consent\nAnita P,9876543220,new@x.in,1990-11-22,yes'), auth);
    expect(r).toEqual({ created: 0, updated: 1, errors: [] });
    expect(existing).toMatchObject({ name: 'Anita Pillai', email: 'keep@x.in', consentWhatsapp: false });
    expect(existing.birthday.toISOString().slice(0, 10)).toBe('1990-11-22');
    // Nothing left to fill: not counted as updated.
    expect((await svc.import(file('name,mobile,birthday\nAnita P,9876543220,1990-11-22'), auth)).updated).toBe(0);
  });

  it('reports every bad-row kind and keeps going', async () => {
    const { svc } = setup();
    const r = await svc.import(file(['name,mobile,email,birthday', ',9876543220,,', 'A,9876543221,not-an-email,', 'B,9876543222,,31-02', 'C,,,'].join('\r\n')), auth);
    expect(r.created).toBe(1); // C has no phone: a walk-up profile
    expect(r.errors).toEqual([
      { row: 2, code: 'NAME_REQUIRED' },
      { row: 3, code: 'EMAIL_INVALID' },
      { row: 4, code: 'BIRTHDAY_INVALID' },
    ]);
  });

  it('a phone repeated inside the file is created once and then treated as existing', async () => {
    const { svc } = setup();
    const r = await svc.import(file('name,mobile,email\nA,9876543220,\nA again,9876543220,a@x.in'), auth);
    expect(r).toMatchObject({ created: 1, updated: 1 });
  });

  it('a failing row is reported as ROW_FAILED without stopping the import', async () => {
    const { svc, repo } = setup();
    let n = 0;
    const real = repo.createCustomer;
    repo.createCustomer = async (d: any) => {
      if (++n === 1) throw new Error('db down');
      return real(d);
    };
    const r = await svc.import(file('name,mobile\nA,9876543220\nB,9876543221'), auth);
    expect(r).toEqual({ created: 1, updated: 0, errors: [{ row: 2, code: 'ROW_FAILED' }] });
  });

  it('rejects a missing file, a file without a name column, an empty file, bad quoting and too many rows', async () => {
    const { svc } = setup();
    expect((await codeOf(svc.import(undefined, auth))).code).toBe('CSV_INVALID');
    expect((await codeOf(svc.import(file('mobile,email\n9876543220,a@x.in'), auth))).code).toBe('CSV_INVALID');
    expect((await codeOf(svc.import(file('\n\n'), auth))).code).toBe('CSV_INVALID');
    expect((await codeOf(svc.import(file('name\n"open'), auth))).code).toBe('CSV_INVALID');
    const many = 'name\n' + Array.from({ length: 5001 }, (_, i) => `n${i}`).join('\n');
    expect(await codeOf(svc.import(file(many), auth))).toMatchObject({ status: 400, code: 'CSV_INVALID' });
  });

  it('accepts exactly 5000 rows', async () => {
    const { svc } = setup();
    const r = await svc.import(file('name\n' + Array.from({ length: 5000 }, (_, i) => `n${i}`).join('\n')), auth);
    expect(r.created).toBe(5000);
  });
});
