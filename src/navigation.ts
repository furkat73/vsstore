import type { OperationKind } from "./domain/types";

export type Route =
  | { name: "home" }
  | { name: "products" }
  | { name: "product"; id: string }
  | { name: "productForm"; id?: string; presetBarcode?: string }
  | { name: "operations"; kind?: OperationKind }
  | { name: "order"; id: string }
  | { name: "orderForm"; id?: string }
  | { name: "operation"; id: string }
  | { name: "saleForm"; productId?: string }
  | { name: "profile" }
  | { name: "settings" }
  | { name: "backup" }
  | { name: "about" };

export type Navigate = (route: Route) => void;

export const asset = (file: string): string => `${import.meta.env.BASE_URL}${file}`;

export const HERO_IMAGE = asset("inventory-still-life.png");
