const MAX_EMAIL_LENGTH = 254;
const MAX_LOCAL_PART_LENGTH = 64;
const EMAIL_PATTERN =
  /^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+(?:\.[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/;

export function isValidEmail(value: string) {
  const email = value.trim();
  return (
    email.length <= MAX_EMAIL_LENGTH &&
    email.indexOf('@') <= MAX_LOCAL_PART_LENGTH &&
    EMAIL_PATTERN.test(email)
  );
}

export function looksLikeEmail(value: string) {
  const email = value.trim();
  const atIndex = email.lastIndexOf('@');
  return atIndex > 0 && atIndex < email.length - 1 && !/\s/.test(email);
}
