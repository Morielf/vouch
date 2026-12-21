// Pure helpers for picking YouTube review videos and their comments. No network, so they can be tested with node --test.

/** Words of a name, lower case, letters and digits only. */
function tokens(s: string): string[] {
  return s.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').split(/[^a-z0-9]+/).filter(Boolean);
}

const FILLER = new Set(['the', 'and', 'with', 'for', 'new', 'edition', 'gen', 'generation', 'wireless', 'eau', 'de', 'parfum', 'toilette', 'edp', 'edt']);

/**
 * Is this video about this product, judged by its title?
 * - At least one word of the name other than the brand must be in the title.
 * - Every model number in the name (a word with a digit, like "17" or "1000xm6") must be in the title,
 *   whole or by its last 3+ characters ("xm6" for "1000xm6"). So an "XM5" video never counts for the XM6.
 */
export function videoMatches(productName: string, brand: string | null, title: string): boolean {
  const brandWords = new Set(tokens(brand ?? ''));
  const name = tokens(productName).filter(w => !brandWords.has(w) && !FILLER.has(w));
  if (name.length === 0) return tokens(title).some(w => brandWords.has(w));
  const titleWords = new Set(tokens(title));
  const compact = tokens(title).join('');
  const hasModel = (m: string) => {
    if (titleWords.has(m)) return true;
    if (m.length <= 3) return false;
    for (let i = 1; i <= m.length - 3; i++) {
      const tail = m.slice(i);
      if (/\d/.test(tail) && /[a-z]/.test(tail) && compact.includes(tail)) return true;
    }
    return false;
  };
  const models = name.filter(w => /\d/.test(w));
  if (!models.every(hasModel)) return false;
  return name.some(w => titleWords.has(w) || (/\d/.test(w) && hasModel(w)));
}

export type RawComment = { id: string; text: string; likes: number; authorChannelId: string | null };

/**
 * Leaves out comments that say nothing about a product: very short ones, links (often spam), lines that are only
 * timestamps or emoji, and the video maker's own comments (usually a pinned ad or "thanks for watching").
 */
export function keepComment(c: RawComment, videoChannelId: string | null): boolean {
  const text = c.text.trim();
  if (videoChannelId && c.authorChannelId === videoChannelId) return false;
  if (/https?:\/\/|www\./i.test(text)) return false;
  const letters = text.replace(/(\d{1,2}:)?\d{1,2}:\d{2}/g, '').replace(/[^\p{L}]/gu, '');
  if (letters.length < 25) return false;
  return true;
}

/**
 * Takes the most-liked comments, at most `perVideo` from any one video, so one creator's audience can't fill the list.
 * Lists come in video order (most relevant first). Returns at most `total`.
 */
export function pickSpread<T extends { likes: number }>(lists: T[][], perVideo: number, total: number): T[] {
  const picked = lists.flatMap(list => [...list].sort((a, b) => b.likes - a.likes).slice(0, perVideo));
  return picked.sort((a, b) => b.likes - a.likes).slice(0, total);
}
