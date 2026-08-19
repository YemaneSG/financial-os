import { canPreviewReceipt, receiptMimeType } from './receipt-file';

describe('receipt file handling', () => {
  it('normalizes browser MIME aliases', () => {
    const file = new File(['synthetic'], 'receipt.jpg', { type: 'image/jpg' });
    expect(receiptMimeType(file)).toBe('image/jpeg');
    expect(canPreviewReceipt(file)).toBe(true);
  });

  it('uses the extension when Safari omits the HEIC MIME type', () => {
    const file = new File(['synthetic'], 'receipt.HEIC', { type: '' });
    expect(receiptMimeType(file)).toBe('image/heic');
    expect(canPreviewReceipt(file)).toBe(false);
  });

  it('rejects unsupported files', () => {
    const file = new File(['synthetic'], 'receipt.pdf', { type: 'application/pdf' });
    expect(receiptMimeType(file)).toBeNull();
  });
});
