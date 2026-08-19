import { Injectable } from '@angular/core';
import { Capacitor } from '@capacitor/core';
import { getApp, getApps, initializeApp } from 'firebase/app';
import {
  getAuth,
  GoogleAuthProvider,
  signInWithPopup,
  signInWithRedirect,
  type Auth,
} from 'firebase/auth';

import { tryReadRuntimeConfig } from '../config/runtime-config';
import { receiptMimeType } from './receipt-file';

export type ReceiptProcessingStatus =
  | 'reserved'
  | 'uploading'
  | 'uploaded'
  | 'queued'
  | 'processing'
  | 'extracted'
  | 'retryable_failed'
  | 'failed'
  | 'abandoned';

export type ReceiptVerificationStatus =
  | 'unreviewed'
  | 'system_validated'
  | 'needs_review'
  | 'human_verified';

export interface ReceiptListItem {
  readonly receipt_id: string;
  readonly processing_status: ReceiptProcessingStatus;
  readonly verification_status: ReceiptVerificationStatus;
  readonly acknowledged_at?: string | null;
  readonly created_at: string;
  readonly current_revision?: {
    readonly merchant_normalized?: string | null;
    readonly purchase_datetime?: string | null;
    readonly currency?: string;
    readonly total_minor?: number | null;
  } | null;
}

interface CreateReceiptResponse {
  readonly receipt_id: string;
  readonly upload_capabilities: readonly {
    readonly asset_id: string;
    readonly ordinal: number;
    readonly upload_url: string;
    readonly allowed_mime_types: readonly string[];
  }[];
}

interface FinalizeReceiptResponse {
  readonly receipt_id: string;
  readonly acknowledged_at: string;
}

export class ReceiptAdapterError extends Error {
  constructor(
    message: string,
    readonly kind: 'configuration' | 'authentication' | 'network' | 'server',
  ) {
    super(message);
  }
}

@Injectable({ providedIn: 'root' })
export class ReceiptApi {
  private auth: Auth | null = null;

  isConfigured(): boolean {
    const config = tryReadRuntimeConfig();
    return Boolean(config?.receiptApi?.baseUrl);
  }

  async signIn(): Promise<void> {
    const auth = this.getAuth();
    const provider = new GoogleAuthProvider();
    if (Capacitor.isNativePlatform()) {
      await signInWithRedirect(auth, provider);
    } else {
      await signInWithPopup(auth, provider);
    }
  }

  async listRecent(limit = 8): Promise<readonly ReceiptListItem[]> {
    const response = await this.request<{ readonly receipts: readonly ReceiptListItem[] }>(
      `/api/v1/receipts?limit=${limit}`,
    );
    return response.receipts;
  }

  async submit(
    clientSubmissionKey: string,
    files: readonly File[],
    onProgress: (completed: number, total: number) => void,
  ): Promise<FinalizeReceiptResponse> {
    const mimeTypes = files.map(receiptMimeType);
    if (mimeTypes.some((mimeType) => mimeType === null)) {
      throw new ReceiptAdapterError('One or more photos use an unsupported format.', 'server');
    }

    const created = await this.request<CreateReceiptResponse>('/api/v1/receipts', {
      method: 'POST',
      body: JSON.stringify({
        client_submission_key: clientSubmissionKey,
        expected_asset_count: files.length,
        captured_at: new Date().toISOString(),
        assets: files.map((file, index) => ({
          ordinal: index + 1,
          declared_mime_type: mimeTypes[index],
          byte_size: file.size,
        })),
      }),
    });

    const capabilities = new Map(created.upload_capabilities.map((item) => [item.ordinal, item]));
    let completed = 0;
    await Promise.all(
      files.map(async (file, index) => {
        const ordinal = index + 1;
        const capability = capabilities.get(ordinal);
        if (!capability) {
          throw new ReceiptAdapterError('The receipt service omitted an upload capability.', 'server');
        }
        const contentType = capability.allowed_mime_types[0] ?? mimeTypes[index];
        if (!contentType) {
          throw new ReceiptAdapterError('The receipt photo type is unavailable.', 'server');
        }
        await this.upload(capability.upload_url, file, contentType);
        completed += 1;
        onProgress(completed, files.length);
      }),
    );

    return this.request<FinalizeReceiptResponse>(
      `/api/v1/receipts/${encodeURIComponent(created.receipt_id)}/finalize`,
      { method: 'POST', body: '{}' },
    );
  }

  private getAuth(): Auth {
    if (this.auth) return this.auth;
    const config = tryReadRuntimeConfig();
    if (!config?.receiptApi?.baseUrl) {
      throw new ReceiptAdapterError('Receipt service configuration is not loaded.', 'configuration');
    }
    const app = getApps().length > 0 ? getApp() : initializeApp(config.firebase);
    this.auth = getAuth(app);
    return this.auth;
  }

  private async request<T>(path: string, options: RequestInit = {}): Promise<T> {
    const config = tryReadRuntimeConfig();
    if (!config?.receiptApi?.baseUrl) {
      throw new ReceiptAdapterError('Receipt service configuration is not loaded.', 'configuration');
    }
    const user = this.getAuth().currentUser;
    if (!user) {
      throw new ReceiptAdapterError('Sign in to access your receipt data.', 'authentication');
    }
    const token = await user.getIdToken();
    let response: Response;
    try {
      response = await fetch(`${config.receiptApi.baseUrl.replace(/\/$/, '')}${path}`, {
        ...options,
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
          ...(options.headers ?? {}),
        },
      });
    } catch {
      throw new ReceiptAdapterError('Could not reach the receipt service.', 'network');
    }
    if (!response.ok) {
      if (response.status === 401 || response.status === 403) {
        throw new ReceiptAdapterError('Your receipt session needs to be refreshed.', 'authentication');
      }
      throw new ReceiptAdapterError('The receipt service could not complete the request.', 'server');
    }
    return response.json() as Promise<T>;
  }

  private upload(url: string, file: File, contentType: string): Promise<void> {
    return new Promise((resolve, reject) => {
      const request = new XMLHttpRequest();
      request.open('PUT', url);
      request.setRequestHeader('Content-Type', contentType);
      request.addEventListener('load', () => {
        if (request.status >= 200 && request.status < 300) resolve();
        else reject(new ReceiptAdapterError('A receipt photo could not be uploaded.', 'network'));
      });
      request.addEventListener('error', () =>
        reject(new ReceiptAdapterError('A receipt photo upload lost its connection.', 'network')),
      );
      request.send(file);
    });
  }
}
