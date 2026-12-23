export type Language = 'en' | 'ta';
export type ThemeMode = 'light' | 'dark';
export type UserRole = 'main_admin' | 'driver';

export type NavPage =
  | 'overview'
  | 'drivers'
  | 'vehicles'
  | 'trips'
  | 'companies'
  | 'payments'
  | 'fuel'
  | 'expenses'
  | 'reports'
  | 'activity'
  | 'sessions'
  | 'audit'
  | 'sync'
  | 'support'
  | 'announcements'
  | 'settings';

export type TripStatus = 'Planned' | 'In Progress' | 'Completed' | 'Cancelled';
export type PaymentMethod = 'Cash' | 'UPI' | 'Bank Transfer' | 'Other';

export interface TripItem {
  id: string;
  itemName: string;
  quantity: number;
  unit: string;
}

export type LocationType = 'company' | 'house' | 'shop' | 'warehouse';

export interface Trip {
  id: string;
  tripCode: string;
  tripDate: string;
  tripCategory?: string;
  startTime: string;
  pickupCompany: string;
  pickupLocation: string;
  pickupLocationType?: LocationType;
  destinationCompany: string;
  destinationLocation: string;
  destinationLocationType?: LocationType;
  goods: TripItem[];
  distanceKm: number;
  baseCharge: number;
  additionalCharge: number;
  totalRevenue: number;
  paidAmount: number;
  status: TripStatus;
  syncStatus: 'synced' | 'pending';
  notes?: string;
}

export interface Company {
  id: string;
  name: string;
  contactPerson: string;
  phone: string;
  location: string;
  totalTrips: number;
  totalRevenue: number;
  totalPaid: number;
  pendingBalance: number;
}

export interface PaymentRecord {
  id: string;
  tripCode: string;
  companyName: string;
  paymentDate: string;
  amount: number;
  method: PaymentMethod;
  referenceNo?: string;
}

export interface FuelRecord {
  id: string;
  purchaseDate: string;
  station: string;
  litres: number;
  pricePerLitre: number;
  totalAmount: number;
  odometerReading: number;
  paymentMethod: PaymentMethod;
}

export interface ExpenseRecord {
  id: string;
  expenseDate: string;
  category: string;
  description: string;
  vendor: string;
  amount: number;
  paymentMethod: PaymentMethod;
}

export interface MonthlyChartPoint {
  month: string;
  revenue: number;
  expenses: number;
  profit: number;
  trips: number;
}
