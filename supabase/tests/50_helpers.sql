-- Pure helper functions.
\set ON_ERROR_STOP on

-- normalize_phone
select tests.ok(public.normalize_phone('9911169308')                = '9911169308',   'normalize: bare');
select tests.ok(public.normalize_phone('9911169308', '91')          = '919911169308', 'normalize: default cc on 10 digits');
select tests.ok(public.normalize_phone('+91 99111-69308', '91')     = '919911169308', 'normalize: formatted + cc, no double prefix');
select tests.ok(public.normalize_phone('09911169308', '91')         = '919911169308', 'normalize: leading 0 national format');
select tests.ok(public.normalize_phone('919911169308.0')            = '919911169308', 'normalize: float artefact');
select tests.ok(public.normalize_phone('0049 465 995573')           = '49465995573',  'normalize: 00 international prefix');
select tests.ok(public.normalize_phone('49465995573', null)         = '49465995573',  'normalize: no default cc for international');
select tests.ok(public.normalize_phone('  ')                        is null,          'normalize: blank -> NULL');
select tests.ok(public.normalize_phone(null)                        is null,          'normalize: null -> NULL');
select tests.ok(public.normalize_phone('abc')                       is null,          'normalize: no digits -> NULL');

-- redact_phones
select tests.ok(public.redact_phones('Call 9911169308 now')                      = 'Call [number hidden] now',     'redact: plain 10 digits');
select tests.ok(public.redact_phones('+91 99111 69308')                           = '[number hidden]',              'redact: spaced international');
select tests.ok(public.redact_phones('+91-99111-69308 / 98765.43210')             = '[number hidden] / [number hidden]', 'redact: dashes and dots');
select tests.ok(public.redact_phones('Quantity: 100 Tablets, Rs. 5,400 - 6,000')  = 'Quantity: 100 Tablets, Rs. 5,400 - 6,000', 'redact: quantities and prices untouched');
select tests.ok(public.redact_phones('Pack 10x10 strips, 500 mg')                 = 'Pack 10x10 strips, 500 mg',    'redact: pack sizes untouched');
select tests.ok(public.redact_phones('1234567')                                   = '1234567',                      'redact: 7 digits is below the threshold');
select tests.ok(public.redact_phones('12345678')                                  = '[number hidden]',              'redact: 8 digits is the threshold');
select tests.ok(public.redact_phones(null) is null,                                                                  'redact: null stays null');

-- try_parse_timestamptz (ISO only, never guesses d/m vs m/d)
select tests.ok(public.try_parse_timestamptz('2026-06-19 20:00:06')        = timestamptz '2026-06-19 20:00:06+05:30', 'ts: naive ISO is IST');
select tests.ok(public.try_parse_timestamptz('2026-06-19T20:00:06Z')       = timestamptz '2026-06-19 20:00:06+00',    'ts: Z offset honoured');
select tests.ok(public.try_parse_timestamptz('2026-06-19T20:00:06+05:30')  = timestamptz '2026-06-19 20:00:06+05:30', 'ts: +05:30 honoured');
select tests.ok(public.try_parse_timestamptz('2026-06-19')                 = timestamptz '2026-06-19 00:00:00+05:30', 'ts: date only');
select tests.ok(public.try_parse_timestamptz('06/19/2026')                 is null, 'ts: ambiguous m/d/y refused (NULL, original kept in source_payload)');
select tests.ok(public.try_parse_timestamptz('07-11-2026 15:51:32')        is null, 'ts: ambiguous d-m-y refused');
select tests.ok(public.try_parse_timestamptz('{{ $json.email_status }}')   is null, 'ts: unresolved n8n template -> NULL');
select tests.ok(public.try_parse_timestamptz('2026-13-45')                 is null, 'ts: impossible date -> NULL');
select tests.ok(public.try_parse_timestamptz('')                           is null, 'ts: blank -> NULL');

-- parse_inquiry_at
select tests.ok(public.parse_inquiry_at('19/06/2026', '6:37 PM')  = timestamptz '2026-06-19 18:37:00+05:30', 'inquiry: d/m/Y + 12h');
select tests.ok(public.parse_inquiry_at('19-06-2026', '18:16')    = timestamptz '2026-06-19 18:16:00+05:30', 'inquiry: d-m-Y + 24h');
select tests.ok(public.parse_inquiry_at('2025-06-16', '14:05')    = timestamptz '2025-06-16 14:05:00+05:30', 'inquiry: ISO date + 24h');
select tests.ok(public.parse_inquiry_at('2025-06-16', null)       = timestamptz '2025-06-16 00:00:00+05:30', 'inquiry: date without time');
select tests.ok(public.parse_inquiry_at('31/02/2026', '10:00')    is null, 'inquiry: impossible date -> NULL');
select tests.ok(public.parse_inquiry_at('garbage', '10:00')       is null, 'inquiry: garbage -> NULL');
select tests.ok(public.parse_inquiry_at(null, null)               is null, 'inquiry: nulls -> NULL');
