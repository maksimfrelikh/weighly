import { useTranslation } from 'react-i18next';

import { SUPPORTED_LOCALES, type SupportedLocale, normalizeLocale } from './index';

const LOCALE_LABELS: Record<SupportedLocale, string> = {
  ru: 'Русский',
  en: 'English',
};

const LOCALE_SHORT_LABELS: Record<SupportedLocale, string> = {
  ru: 'RU',
  en: 'EN',
};

export function LanguageSwitcher() {
  const { t, i18n } = useTranslation('navigation');
  const currentLocale = normalizeLocale(i18n.resolvedLanguage ?? i18n.language);

  function handleSelect(next: SupportedLocale) {
    if (next === currentLocale) {
      return;
    }
    void i18n.changeLanguage(next);
  }

  return (
    <div
      aria-label={t('languageSwitcher.ariaLabel')}
      className="language-switcher"
      data-locale={currentLocale}
      role="group"
    >
      {SUPPORTED_LOCALES.map((locale) => (
        <button
          aria-label={LOCALE_LABELS[locale]}
          aria-pressed={locale === currentLocale}
          className="language-switcher-option"
          key={locale}
          lang={locale}
          onClick={() => handleSelect(locale)}
          title={LOCALE_LABELS[locale]}
          type="button"
        >
          {LOCALE_SHORT_LABELS[locale]}
        </button>
      ))}
    </div>
  );
}
