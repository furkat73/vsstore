import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from "react";
import { openDatabase, type SqlDriver } from "../db/driver";
import { ensureSeedData } from "../db/seed";
import { loadSettings } from "../db/repositories/settings";
import { listProducts, getStockSummary } from "../db/repositories/products";
import { listOrders, countOrders } from "../db/repositories/orders";
import { listOperations, countOperationsByKind } from "../db/repositories/operations";
import { saveSettings as persistSettings } from "../db/repositories/settings";
import type {
  AppSettings,
  Operation,
  OperationKind,
  Order,
  OrderStatus,
  Product,
  StockSummary,
} from "../domain/types";

interface AppStoreValue {
  ready: boolean;
  error: string | null;
  backend: "native" | "web";
  settings: AppSettings;
  products: Product[];
  orders: Order[];
  operations: Operation[];
  summary: StockSummary;
  orderCounts: Record<OrderStatus, number>;
  operationCounts: Record<OperationKind, { open: number; done: number }>;
  db: SqlDriver | null;
  refresh: () => Promise<void>;
  updateSettings: (patch: Partial<AppSettings>) => Promise<void>;
  toast: (message: string) => void;
  message: string;
}

const DEFAULT_SUMMARY: StockSummary = {
  stockQty: 0,
  reservedQty: 0,
  stockValue: 0,
  retailValue: 0,
  productCount: 0,
};

const EMPTY_SETTINGS: AppSettings = {
  fxRateToUzs: 12750,
  logisticsRatePerKg: 12100,
  markupMultiplier: 3,
  extraCostPerUnit: 0,
  roundStepUzs: 1000,
  companyName: "Victoria’s Secret",
  managerName: "Менеджер",
  warehouse: "Склад",
  currency: "сум",
  nextOrderNumber: 1001,
  nextOperationNumber: 1001,
  seededAt: null,
};

const AppStoreContext = createContext<AppStoreValue | null>(null);

export function AppStoreProvider({ children }: { children: ReactNode }) {
  const [ready, setReady] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [backend, setBackend] = useState<"native" | "web">("web");
  const [settings, setSettings] = useState<AppSettings>(EMPTY_SETTINGS);
  const [products, setProducts] = useState<Product[]>([]);
  const [orders, setOrders] = useState<Order[]>([]);
  const [operations, setOperations] = useState<Operation[]>([]);
  const [summary, setSummary] = useState<StockSummary>(DEFAULT_SUMMARY);
  const [orderCounts, setOrderCounts] = useState<Record<OrderStatus, number>>({
    draft: 0,
    sent: 0,
    confirmed: 0,
    received: 0,
  });
  const [operationCounts, setOperationCounts] = useState<
    Record<OperationKind, { open: number; done: number }>
  >({
    receipt: { open: 0, done: 0 },
    sale: { open: 0, done: 0 },
    pick: { open: 0, done: 0 },
    shipment: { open: 0, done: 0 },
  });
  const [db, setDb] = useState<SqlDriver | null>(null);
  const [message, setMessage] = useState("");
  const messageTimer = useRef<number | null>(null);

  const toast = useCallback((text: string) => {
    setMessage(text);
    if (messageTimer.current) window.clearTimeout(messageTimer.current);
    messageTimer.current = window.setTimeout(() => setMessage(""), 2600);
  }, []);

  const loadEverything = useCallback(async (driver: SqlDriver) => {
    const [productRows, orderRows, operationRows, stock, orderStats, operationStats] =
      await Promise.all([
        listProducts(driver),
        listOrders(driver),
        listOperations(driver),
        getStockSummary(driver),
        countOrders(driver),
        countOperationsByKind(driver),
      ]);
    const currentSettings = await loadSettings(driver);
    setProducts(productRows);
    setOrders(orderRows);
    setOperations(operationRows);
    setSummary(stock);
    setOrderCounts(orderStats);
    setOperationCounts(operationStats);
    setSettings(currentSettings);
  }, []);

  const refresh = useCallback(async () => {
    if (!db) return;
    await loadEverything(db);
  }, [db, loadEverything]);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const driver = await openDatabase();
        if (cancelled) return;
        setBackend(driver.backend);
        const initial = await loadSettings(driver);
        const seeded = await ensureSeedData(driver, initial);
        if (cancelled) return;
        setDb(driver);
        setSettings(seeded);
        await loadEverything(driver);
        if (!cancelled) setReady(true);
      } catch (cause) {
        if (!cancelled) {
          setError(cause instanceof Error ? cause.message : String(cause));
        }
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [loadEverything]);

  const updateSettings = useCallback(
    async (patch: Partial<AppSettings>) => {
      if (!db) return;
      const saved = await persistSettings(db, patch);
      setSettings(saved);
    },
    [db],
  );

  const value = useMemo<AppStoreValue>(
    () => ({
      ready,
      error,
      backend,
      settings,
      products,
      orders,
      operations,
      summary,
      orderCounts,
      operationCounts,
      db,
      refresh,
      updateSettings,
      toast,
      message,
    }),
    [
      ready,
      error,
      backend,
      settings,
      products,
      orders,
      operations,
      summary,
      orderCounts,
      operationCounts,
      db,
      refresh,
      updateSettings,
      toast,
      message,
    ],
  );

  return <AppStoreContext.Provider value={value}>{children}</AppStoreContext.Provider>;
}

export function useAppStore(): AppStoreValue {
  const context = useContext(AppStoreContext);
  if (!context) throw new Error("useAppStore должен использоваться внутри AppStoreProvider");
  return context;
}
