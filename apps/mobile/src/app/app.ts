import { Component, computed, inject, OnDestroy, OnInit, signal } from '@angular/core';
import { Capacitor } from '@capacitor/core';

import { PlaidReturnCoordinator } from './core/native/plaid-return';
import {
  ReceiptAdapterError,
  ReceiptApi,
  type ReceiptListItem,
} from './core/receipts/receipt-api';
import { canPreviewReceipt, receiptMimeType } from './core/receipts/receipt-file';

type AppView = 'home' | 'activity' | 'capture' | 'reflect';
type ActivityFilter = 'all' | 'food' | 'shopping' | 'bills';
type ReflectionChoiceTone = 'positive' | 'neutral' | 'negative';

interface ActivityItem {
  readonly id: string;
  readonly merchant: string;
  readonly detail: string;
  readonly date: string;
  readonly amount: string;
  readonly category: Exclude<ActivityFilter, 'all'>;
  readonly glyph: string;
  readonly pending?: boolean;
  readonly receipt?: boolean;
}

interface ReflectionChoice {
  readonly id: string;
  readonly label: string;
  readonly shortLabel: string;
  readonly tone: ReflectionChoiceTone;
}

interface ReflectionItem {
  readonly id: string;
  readonly merchant: string;
  readonly item: string;
  readonly context: string;
  readonly amount: string;
  readonly date: string;
  readonly question: string;
  readonly prompt: string;
  readonly choices: readonly [ReflectionChoice, ReflectionChoice, ReflectionChoice];
  readonly accent: string;
}

interface ReflectionAnswer {
  readonly item: ReflectionItem;
  readonly choice: ReflectionChoice | null;
}

interface ReceiptDraftPhoto {
  readonly id: string;
  readonly file: File;
  readonly objectUrl: string;
}

type ReceiptDataState = 'idle' | 'loading' | 'ready' | 'configuration' | 'authentication' | 'error';
type ReceiptSubmitState = 'draft' | 'uploading' | 'finalizing' | 'saved';

const ACTIVITY: readonly ActivityItem[] = [
  {
    id: 'activity-1',
    merchant: 'Costco',
    detail: 'Groceries & household',
    date: 'Today',
    amount: '$126.48',
    category: 'shopping',
    glyph: 'C',
    receipt: true,
  },
  {
    id: 'activity-2',
    merchant: 'H-E-B',
    detail: 'Groceries',
    date: 'Yesterday',
    amount: '$54.21',
    category: 'food',
    glyph: 'H',
    receipt: true,
  },
  {
    id: 'activity-3',
    merchant: 'CenterPoint Energy',
    detail: 'Utilities',
    date: 'Aug 14',
    amount: '$87.16',
    category: 'bills',
    glyph: 'E',
  },
  {
    id: 'activity-4',
    merchant: 'Local Coffee',
    detail: 'Dining',
    date: 'Aug 13',
    amount: '$6.75',
    category: 'food',
    glyph: 'L',
    pending: true,
  },
  {
    id: 'activity-5',
    merchant: 'Target',
    detail: 'Shopping',
    date: 'Aug 12',
    amount: '$42.38',
    category: 'shopping',
    glyph: 'T',
  },
];

const REFLECTIONS: readonly ReflectionItem[] = [
  {
    id: 'reflection-1',
    merchant: 'Costco',
    item: 'Portable label maker',
    context: 'Added during the weekly grocery trip',
    amount: '$39.99',
    date: 'Purchased 8 days ago',
    question: 'Is this purchase serving you?',
    prompt: 'Think about whether it has earned a place in your routine.',
    accent: '#f0a45d',
    choices: [
      { id: 'not-serving', label: 'Not really', shortLabel: 'Not really', tone: 'negative' },
      { id: 'unsure', label: 'Not sure yet', shortLabel: 'Unsure', tone: 'neutral' },
      { id: 'serving', label: 'Serving me', shortLabel: 'Serving me', tone: 'positive' },
    ],
  },
  {
    id: 'reflection-2',
    merchant: 'Costco',
    item: 'Protein shakes · 18 pack',
    context: 'Repeat purchase · bought 4 times',
    amount: '$31.99',
    date: 'Purchased 8 days ago',
    question: 'Would you buy this again?',
    prompt: 'Your answer helps separate useful repeats from automatic ones.',
    accent: '#6d9f7d',
    choices: [
      { id: 'would-not-buy', label: 'Would not', shortLabel: 'Would not', tone: 'negative' },
      { id: 'unsure', label: 'Not sure', shortLabel: 'Unsure', tone: 'neutral' },
      { id: 'would-buy', label: 'Absolutely', shortLabel: 'Buy again', tone: 'positive' },
    ],
  },
  {
    id: 'reflection-3',
    merchant: 'Local Coffee',
    item: 'Afternoon coffee',
    context: 'Different from your usual weekday pattern',
    amount: '$6.75',
    date: 'Purchased 3 days ago',
    question: 'How planned was this?',
    prompt: 'There is no wrong answer. This is context, not a judgment.',
    accent: '#6d88b3',
    choices: [
      { id: 'in-the-moment', label: 'In the moment', shortLabel: 'In the moment', tone: 'negative' },
      { id: 'unsure', label: 'Hard to say', shortLabel: 'Unsure', tone: 'neutral' },
      { id: 'planned', label: 'Planned', shortLabel: 'Planned', tone: 'positive' },
    ],
  },
];

@Component({
  selector: 'app-root',
  templateUrl: './app.html',
  styleUrl: './app.scss',
})
export class App implements OnInit, OnDestroy {
  private readonly plaidReturnCoordinator = inject(PlaidReturnCoordinator);
  private readonly receiptApi = inject(ReceiptApi);
  private touchStartX: number | null = null;

  readonly plaidReturn = this.plaidReturnCoordinator.returnSignal;
  readonly plaidReturnListener = this.plaidReturnCoordinator.listenerState;
  readonly plaidReturnDisposition = this.plaidReturnCoordinator.disposition;

  readonly currentView = signal<AppView>('home');
  readonly activityFilter = signal<ActivityFilter>('all');
  readonly activitySearch = signal('');
  readonly reflectionIndex = signal(0);
  readonly reflectionHistory = signal<readonly ReflectionAnswer[]>([]);
  readonly toast = signal<string | null>(null);
  readonly receiptPhotos = signal<readonly ReceiptDraftPhoto[]>([]);
  readonly receiptDataState = signal<ReceiptDataState>('idle');
  readonly receiptSubmitState = signal<ReceiptSubmitState>('draft');
  readonly receiptMessage = signal<string | null>(null);
  readonly receiptUploadProgress = signal(0);
  readonly recentReceipts = signal<readonly ReceiptListItem[]>([]);
  readonly receiptConfigured = this.receiptApi.isConfigured();
  private receiptSubmissionKey: string | null = null;
  private receiptSubmissionAttempted = false;

  readonly recentActivity = ACTIVITY.slice(0, 3);
  readonly reflectionTotal = REFLECTIONS.length;
  readonly filteredActivity = computed(() => {
    const filter = this.activityFilter();
    const query = this.activitySearch().trim().toLowerCase();

    return ACTIVITY.filter((item) => {
      const matchesFilter = filter === 'all' || item.category === filter;
      const matchesQuery =
        !query ||
        item.merchant.toLowerCase().includes(query) ||
        item.detail.toLowerCase().includes(query);
      return matchesFilter && matchesQuery;
    });
  });
  readonly currentReflection = computed(() => REFLECTIONS[this.reflectionIndex()] ?? null);
  readonly reflectionProgress = computed(() =>
    Math.round((this.reflectionIndex() / this.reflectionTotal) * 100),
  );
  readonly completedReflections = computed(
    () => this.reflectionHistory().filter((entry) => entry.choice !== null).length,
  );

  ngOnInit(): void {
    if (Capacitor.isNativePlatform()) {
      void this.plaidReturnCoordinator.start().catch(() => undefined);
    }
  }

  ngOnDestroy(): void {
    void this.plaidReturnCoordinator.stop().catch(() => undefined);
    this.releaseReceiptPhotos();
  }

  setView(view: AppView): void {
    this.currentView.set(view);
    this.toast.set(null);
    if (view === 'capture' && this.receiptDataState() === 'idle') {
      void this.loadRecentReceipts();
    }
  }

  addReceiptPhotos(event: Event): void {
    const input = event.target as HTMLInputElement;
    const selected = Array.from(input.files ?? []);
    input.value = '';
    if (selected.length === 0) return;

    const available = 10 - this.receiptPhotos().length;
    const accepted: ReceiptDraftPhoto[] = [];
    for (const file of selected.slice(0, available)) {
      if (file.size > 10 * 1024 * 1024 || receiptMimeType(file) === null) continue;
      accepted.push({ id: crypto.randomUUID(), file, objectUrl: URL.createObjectURL(file) });
    }
    if (accepted.length === 0) {
      this.receiptMessage.set('Choose a JPEG, PNG, HEIC, HEIF, or WebP photo under 10 MB.');
      return;
    }
    if (!this.receiptSubmissionKey || this.receiptSubmissionAttempted) {
      this.receiptSubmissionKey = crypto.randomUUID();
      this.receiptSubmissionAttempted = false;
    }
    this.receiptPhotos.update((photos) => [...photos, ...accepted]);
    this.receiptSubmitState.set('draft');
    this.receiptMessage.set(
      selected.length > accepted.length ? 'Some photos were skipped because of format, size, or the 10-photo limit.' : null,
    );
  }

  removeReceiptPhoto(id: string): void {
    const photo = this.receiptPhotos().find((item) => item.id === id);
    if (photo) URL.revokeObjectURL(photo.objectUrl);
    this.receiptPhotos.update((photos) => photos.filter((item) => item.id !== id));
    if (this.receiptPhotos().length === 0) {
      this.receiptSubmissionKey = null;
      this.receiptSubmissionAttempted = false;
    } else if (this.receiptSubmissionAttempted) {
      this.receiptSubmissionKey = crypto.randomUUID();
      this.receiptSubmissionAttempted = false;
    }
  }

  canPreviewReceipt(file: File): boolean {
    return canPreviewReceipt(file);
  }

  async signInForReceipts(): Promise<void> {
    this.receiptMessage.set(null);
    try {
      await this.receiptApi.signIn();
      await this.loadRecentReceipts();
    } catch {
      this.receiptMessage.set('Sign-in did not complete. Try again from the receipt screen.');
    }
  }

  async loadRecentReceipts(): Promise<void> {
    this.receiptDataState.set('loading');
    try {
      this.recentReceipts.set(await this.receiptApi.listRecent());
      this.receiptDataState.set('ready');
    } catch (error) {
      if (error instanceof ReceiptAdapterError) {
        this.receiptDataState.set(error.kind === 'configuration' ? 'configuration' : error.kind === 'authentication' ? 'authentication' : 'error');
        this.receiptMessage.set(error.message);
      } else {
        this.receiptDataState.set('error');
        this.receiptMessage.set('Receipt activity is temporarily unavailable.');
      }
    }
  }

  async submitReceipt(): Promise<void> {
    const photos = this.receiptPhotos();
    if (photos.length === 0 || !this.receiptSubmissionKey) return;
    this.receiptMessage.set(null);
    this.receiptUploadProgress.set(0);
    this.receiptSubmitState.set('uploading');
    this.receiptSubmissionAttempted = true;
    try {
      const result = await this.receiptApi.submit(
        this.receiptSubmissionKey,
        photos.map((photo) => photo.file),
        (completed, total) => {
          this.receiptUploadProgress.set(Math.round((completed / total) * 100));
          if (completed === total) this.receiptSubmitState.set('finalizing');
        },
      );
      this.releaseReceiptPhotos();
      this.receiptSubmissionKey = null;
      this.receiptSubmissionAttempted = false;
      this.receiptSubmitState.set('saved');
      this.receiptMessage.set(`Receipt safely acknowledged at ${this.formatReceiptTime(result.acknowledged_at)}.`);
      await this.loadRecentReceipts();
    } catch (error) {
      this.receiptSubmitState.set('draft');
      if (error instanceof ReceiptAdapterError) {
        this.receiptMessage.set(error.message);
        if (error.kind === 'authentication') this.receiptDataState.set('authentication');
      } else {
        this.receiptMessage.set('The receipt was not acknowledged. Your draft is still here—tap Retry.');
      }
    }
  }

  resetReceiptDraft(): void {
    this.releaseReceiptPhotos();
    this.receiptSubmissionKey = null;
    this.receiptSubmissionAttempted = false;
    this.receiptSubmitState.set('draft');
    this.receiptUploadProgress.set(0);
    this.receiptMessage.set(null);
  }

  receiptMerchant(receipt: ReceiptListItem): string {
    return receipt.current_revision?.merchant_normalized || 'Receipt processing';
  }

  receiptAmount(receipt: ReceiptListItem): string {
    const amount = receipt.current_revision?.total_minor;
    if (amount === null || amount === undefined) return '—';
    return new Intl.NumberFormat('en-US', {
      style: 'currency',
      currency: receipt.current_revision?.currency || 'USD',
    }).format(amount / 100);
  }

  receiptStatus(receipt: ReceiptListItem): string {
    if (receipt.processing_status === 'failed' || receipt.processing_status === 'retryable_failed') return 'Needs attention';
    if (receipt.verification_status === 'needs_review') return 'Needs review';
    if (receipt.processing_status === 'extracted') return 'Ready';
    if (receipt.processing_status === 'processing') return 'Processing';
    return 'Saved';
  }

  formatReceiptTime(value: string): string {
    return new Intl.DateTimeFormat('en-US', { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }).format(new Date(value));
  }

  private releaseReceiptPhotos(): void {
    for (const photo of this.receiptPhotos()) URL.revokeObjectURL(photo.objectUrl);
    this.receiptPhotos.set([]);
  }

  setActivityFilter(filter: ActivityFilter): void {
    this.activityFilter.set(filter);
  }

  setActivitySearch(event: Event): void {
    this.activitySearch.set((event.target as HTMLInputElement).value);
  }

  answerReflection(choice: ReflectionChoice): void {
    const item = this.currentReflection();
    if (!item) return;

    this.reflectionHistory.update((history) => [...history, { item, choice }]);
    this.reflectionIndex.update((index) => index + 1);
    this.toast.set(`Saved: ${choice.shortLabel}`);
  }

  skipReflection(): void {
    const item = this.currentReflection();
    if (!item) return;

    this.reflectionHistory.update((history) => [...history, { item, choice: null }]);
    this.reflectionIndex.update((index) => index + 1);
    this.toast.set('Skipped — no label was recorded');
  }

  undoReflection(): void {
    const history = this.reflectionHistory();
    if (history.length === 0) return;

    this.reflectionHistory.set(history.slice(0, -1));
    this.reflectionIndex.update((index) => Math.max(0, index - 1));
    this.toast.set('Last answer undone');
  }

  restartReflection(): void {
    this.reflectionHistory.set([]);
    this.reflectionIndex.set(0);
    this.toast.set(null);
  }

  onTouchStart(event: TouchEvent): void {
    this.touchStartX = event.changedTouches[0]?.clientX ?? null;
  }

  onTouchEnd(event: TouchEvent): void {
    const item = this.currentReflection();
    const endX = event.changedTouches[0]?.clientX;
    if (!item || this.touchStartX === null || endX === undefined) return;

    const movement = endX - this.touchStartX;
    this.touchStartX = null;
    if (Math.abs(movement) < 72) return;

    this.answerReflection(movement > 0 ? item.choices[2] : item.choices[0]);
  }
}
