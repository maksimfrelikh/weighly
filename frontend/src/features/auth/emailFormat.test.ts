import { describe, expect, it } from 'vitest';

import { isValidEmail, looksLikeEmail } from './emailFormat';

describe('isValidEmail', () => {
  it.each([
    'admin@example.com',
    '  admin@example.com  ',
    'first.last+tag@mail.example.co',
    "o'brien@sub-domain.example.org",
  ])('accepts %s', (email) => {
    expect(isValidEmail(email)).toBe(true);
  });

  it.each([
    '',
    'admin',
    'admin@',
    '@example.com',
    'admin@example',
    'admin@example.',
    'admin@.example.com',
    'admin@example..com',
    'admin@-example.com',
    'admin@example-.com',
    'ad min@example.com',
    'admin..dots@example.com',
    '.admin@example.com',
    'a@b@example.com',
    `${'a'.repeat(65)}@example.com`,
    `admin@${'a'.repeat(64)}.com`,
    `${'a'.repeat(60)}@${'b'.repeat(63)}.${'c'.repeat(63)}.${'d'.repeat(63)}.com`,
  ])('rejects %j', (email) => {
    expect(isValidEmail(email)).toBe(false);
  });
});

describe('looksLikeEmail', () => {
  it('accepts anything with both sides of the @', () => {
    expect(looksLikeEmail('admin@localhost')).toBe(true);
    expect(looksLikeEmail('admin@example.com')).toBe(true);
  });

  it('rejects input without an address shape', () => {
    expect(looksLikeEmail('admin')).toBe(false);
    expect(looksLikeEmail('admin@')).toBe(false);
    expect(looksLikeEmail('@example.com')).toBe(false);
    expect(looksLikeEmail('ad min@example.com')).toBe(false);
  });
});
