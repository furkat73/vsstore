import { useEffect, useRef, useState } from "react";
import { AppStoreProvider, useAppStore } from "./state/AppStore";
import type { Navigate, Route } from "./navigation";
import { HERO_IMAGE } from "./navigation";
import { Icon } from "./ui/Icon";
import HomeScreen from "./screens/HomeScreen";
import ProductsScreen from "./screens/ProductsScreen";
import ProductDetailScreen from "./screens/ProductDetailScreen";
import ProductFormScreen from "./screens/ProductFormScreen";
import OperationsScreen from "./screens/OperationsScreen";
import OrderDetailScreen from "./screens/OrderDetailScreen";
import OrderFormScreen from "./screens/OrderFormScreen";
import OperationScreen from "./screens/operations/OperationScreen";
import SaleFormScreen from "./screens/SaleFormScreen";
import ProfileScreen from "./screens/ProfileScreen";
import SettingsScreen from "./screens/SettingsScreen";
import BackupScreen from "./screens/BackupScreen";
import AboutScreen from "./screens/AboutScreen";
import ScannerSheet from "./components/ScannerSheet";

const ROOT_TABS: { route: Route; label: string; icon: "home" | "box" | "scan" | "chart" | "user" }[] = [
  { route: { name: "home" }, label: "Главная", icon: "home" },
  { route: { name: "products" }, label: "Товары", icon: "box" },
  { route: { name: "home" }, label: "Сканер", icon: "scan" },
  { route: { name: "operations" }, label: "Операции", icon: "chart" },
  { route: { name: "profile" }, label: "Профиль", icon: "user" },
];

function greeting(): string {
  const hour = new Date().getHours();
  if (hour < 12) return "Доброе утро";
  if (hour < 18) return "Добрый день";
  return "Добрый вечер";
}

function Shell() {
  const { ready, error, settings, message } = useAppStore();
  const [stack, setStack] = useState<Route[]>([{ name: "home" }]);
  const [scannerOpen, setScannerOpen] = useState(false);

  const route = stack[stack.length - 1];
  const scrollRef = useRef<HTMLElement | null>(null);

  useEffect(() => {
    scrollRef.current?.scrollTo({ top: 0 });
  }, [route]);

  const navigate: Navigate = (next) => setStack((current) => [...current, next]);
  const replace: Navigate = (next) =>
    setStack((current) => [...current.slice(0, -1), next]);
  const goBack = () => setStack((current) => (current.length > 1 ? current.slice(0, -1) : current));
  const resetTo = (next: Route) => setStack([next]);

  const firstName = settings.managerName.split(" ")[0] || "Анна";

  const header =
    route.name === "home"
      ? { kicker: `${settings.companyName} · ${settings.warehouse}`, title: `${greeting()}, ${firstName}` }
      : route.name === "products"
        ? { kicker: "Каталог", title: "Товары" }
        : route.name === "profile"
          ? { kicker: "Аккаунт", title: "Профиль" }
          : null;

  const isRootTab =
    route.name === "home" || route.name === "products" || route.name === "operations" || route.name === "profile";

  if (error) {
    return (
      <main className="min-h-screen bg-[#F3F0ED] p-6 text-[#272421]">
        <div className="mx-auto max-w-[380px] rounded-[24px] border border-[#EFD9DE] bg-white p-5">
          <p className="text-[13px] font-semibold text-[#B95F76]">Не удалось открыть базу данных</p>
          <p className="mt-2 text-[11px] leading-5 text-[#8C817B]">{error}</p>
          <button
            type="button"
            onClick={() => window.location.reload()}
            className="mt-4 h-11 w-full rounded-[14px] bg-[#A95E72] text-[12px] font-semibold text-white"
          >
            Перезапустить приложение
          </button>
        </div>
      </main>
    );
  }

  if (!ready) {
    return (
      <main className="min-h-screen bg-[#F3F0ED]">
        <div className="mobile-shell relative mx-auto flex min-h-screen w-full max-w-[430px] flex-col items-center justify-center bg-[#FBFAF8] px-8">
          <div className="relative h-24 w-24 overflow-hidden rounded-[28px] bg-[#332D2A]">
            <img src={HERO_IMAGE} alt="" className="h-full w-full object-cover opacity-50" />
            <span className="absolute inset-0 grid place-items-center">
              <Icon name="box" size={30} className="text-white" />
            </span>
          </div>
          <p className="mt-5 text-[14px] font-semibold">Victoria’s Secret Inventory</p>
          <p className="mt-1 text-[10px] text-[#9B918B]">Открываем локальную базу SQLite…</p>
          <div className="mt-4 h-1 w-32 overflow-hidden rounded-full bg-[#EFE8E3]">
            <div className="h-full w-1/2 animate-[loading_1.2s_ease-in-out_infinite] rounded-full bg-[#A95E72]" />
          </div>
        </div>
      </main>
    );
  }

  return (
    <main className="min-h-screen bg-[#F3F0ED] text-[#272421]">
      <div className="mobile-shell relative mx-auto flex h-[100dvh] max-h-[100dvh] w-full max-w-[430px] flex-col overflow-hidden bg-[#FBFAF8] shadow-[0_0_50px_rgba(52,40,34,0.08)]">
        {header && (
          <header className="shrink-0 px-5 pb-1 pt-5">
            <div className="flex items-center justify-between">
              <div className="min-w-0">
                <p className="truncate text-[11px] font-semibold tracking-[0.12em] text-[#A7837D] uppercase">
                  {header.kicker}
                </p>
                <h1 className="mt-1 truncate text-[25px] font-semibold tracking-[-0.035em]">
                  {header.title}
                </h1>
              </div>
              <button
                type="button"
                onClick={() => resetTo({ name: "operations" })}
                aria-label="Операции"
                className="relative grid h-11 w-11 shrink-0 place-items-center rounded-full border border-[#E8E1DC] bg-white text-[#4D4641] transition active:scale-95"
              >
                <Icon name="bell" size={19} />
                <span className="absolute right-2 top-2 h-2 w-2 rounded-full border-2 border-white bg-[#C26C80]" />
              </button>
            </div>
            {route.name === "home" && (
              <button
                type="button"
                onClick={() => resetTo({ name: "products" })}
                className="mt-4 flex h-11 w-full items-center gap-3 rounded-2xl border border-[#EAE4DF] bg-white px-4 text-left text-[12px] text-[#A79C95] shadow-[0_4px_18px_rgba(61,47,39,0.04)]"
              >
                <Icon name="search" size={18} />
                <span className="flex-1">Найти товар, бренд или SKU</span>
                <Icon name="scan" size={18} className="text-[#A2596C]" />
              </button>
            )}
          </header>
        )}

        <section
          ref={scrollRef}
          className="hide-scrollbar min-h-0 flex-1 overflow-y-auto px-5 pb-28 pt-3"
        >
          {route.name === "home" && <HomeScreen navigate={navigate} />}

          {route.name === "products" && <ProductsScreen navigate={navigate} />}

          {route.name === "product" && (
            <ProductDetailScreen id={route.id} navigate={navigate} goBack={goBack} />
          )}

          {route.name === "productForm" && (
            <ProductFormScreen
              id={route.id}
              presetBarcode={route.presetBarcode}
              navigate={navigate}
              replace={replace}
              goBack={goBack}
            />
          )}

          {route.name === "operations" && (
            <OperationsScreen kind={route.kind} navigate={navigate} />
          )}

          {route.name === "order" && (
            <OrderDetailScreen id={route.id} navigate={navigate} goBack={goBack} />
          )}

          {route.name === "orderForm" && (
            <OrderFormScreen id={route.id} replace={replace} goBack={goBack} />
          )}

          {route.name === "operation" && (
            <OperationScreen id={route.id} navigate={navigate} goBack={goBack} />
          )}

          {route.name === "saleForm" && (
            <SaleFormScreen productId={route.productId} replace={replace} goBack={goBack} />
          )}

          {route.name === "profile" && <ProfileScreen navigate={navigate} />}

          {route.name === "settings" && <SettingsScreen goBack={goBack} />}

          {route.name === "backup" && <BackupScreen goBack={goBack} />}

          {route.name === "about" && <AboutScreen goBack={goBack} />}
        </section>

        {isRootTab && (
          <nav className="absolute inset-x-0 bottom-0 z-30 flex h-[86px] items-start justify-around border-t border-[#EAE3DE] bg-[#FBFAF8]/97 px-2 pt-3 backdrop-blur-xl">
            {ROOT_TABS.map((item) => {
              const isScan = item.label === "Сканер";
              const selected =
                !isScan &&
                (route.name === item.route.name ||
                  (item.route.name === "operations" && route.name === "operations"));
              return (
                <button
                  key={item.label}
                  type="button"
                  onClick={() => {
                    if (isScan) {
                      setScannerOpen(true);
                      return;
                    }
                    resetTo(item.route);
                  }}
                  className={`flex w-[64px] flex-col items-center gap-1 text-[9px] font-medium ${
                    selected ? "text-[#A2596C]" : "text-[#928984]"
                  }`}
                >
                  <span
                    className={
                      isScan
                        ? "-mt-7 grid h-[56px] w-[56px] place-items-center rounded-full border-[5px] border-[#FBFAF8] bg-[#A95E72] text-white shadow-[0_7px_20px_rgba(134,73,89,0.3)]"
                        : "grid h-7 place-items-center"
                    }
                  >
                    <Icon name={item.icon} size={isScan ? 23 : 20} />
                  </span>
                  <span className={isScan ? "mt-0.5" : ""}>{item.label}</span>
                </button>
              );
            })}
          </nav>
        )}

        <ScannerSheet
          open={scannerOpen}
          onClose={() => setScannerOpen(false)}
          mode="global"
          navigate={(next) => {
            setScannerOpen(false);
            navigate(next);
          }}
        />

        {message && (
          <div className="pointer-events-none absolute bottom-24 left-1/2 z-50 w-max max-w-[330px] -translate-x-1/2 rounded-full bg-[#2E2926] px-4 py-2.5 text-center text-[10.5px] font-medium text-white shadow-xl">
            {message}
          </div>
        )}
      </div>
    </main>
  );
}

export default function App() {
  return (
    <AppStoreProvider>
      <Shell />
    </AppStoreProvider>
  );
}
