import i18n from "@/platform/i18n";

// The pages' HTML is written in English: the language and title follow the messages actually shown, so that screen
// readers pick the right voice. The language comes from the messages, not the browser, because a browser language
// without translations shows the English messages.
export function localizeDocument(title: string) {
  document.documentElement.lang = i18n("htmlLang");
  document.title = title;
}
