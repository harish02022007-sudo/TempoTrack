import { supabase } from '../lib/supabase';
import type {
  Company,
  ExpenseRecord,
  FuelRecord,
  PaymentMethod,
  PaymentRecord,
  Trip,
  TripStatus,
} from '../types';

export async function fetchLiveTrips(): Promise<Trip[]> {
  if (!supabase) return [];
  const [tripsRes, itemsRes, compRes, payRes] = await Promise.all([
    supabase
      .from('trips')
      .select('id, trip_code, trip_date, trip_category, start_time, pickup_company_id, pickup_location, pickup_location_type, pickup_location_name, pickup_address, destination_company_id, destination_location, destination_location_type, destination_location_name, destination_address, distance_km, base_charge, additional_charge, total_revenue, status, notes')
      .is('deleted_at', null)
      .order('trip_date', { ascending: false })
      .limit(200),
    supabase.from('trip_items').select('id, trip_id, item_name, quantity, unit').is('deleted_at', null),
    supabase.from('companies').select('id, name').is('deleted_at', null),
    supabase.from('payments').select('trip_id, amount').is('deleted_at', null),
  ]);
  if (tripsRes.error) throw tripsRes.error;

  const compMap = new Map<string, string>();
  for (const c of compRes.data ?? []) compMap.set(c.id as string, c.name as string);

  const paidMap = new Map<string, number>();
  for (const p of payRes.data ?? []) {
    const tid = p.trip_id as string;
    paidMap.set(tid, (paidMap.get(tid) ?? 0) + Number(p.amount ?? 0));
  }

  return (tripsRes.data ?? []).map((t) => {
    const id = t.id as string;
    const goods = (itemsRes.data ?? [])
      .filter((i) => i.trip_id === id)
      .map((i) => ({
        id: i.id as string,
        itemName: i.item_name as string,
        quantity: Number(i.quantity ?? 0),
        unit: i.unit as string,
      }));
    return {
      id,
      tripCode: t.trip_code as string,
      tripDate: t.trip_date as string,
      tripCategory: (t.trip_category as string) ?? 'Industrial Goods Transport',
      startTime: (t.start_time as string) ?? '',
      pickupCompany:
        (t.pickup_location_name as string) ||
        compMap.get(t.pickup_company_id as string) ||
        'Pickup Location',
      pickupLocation: (t.pickup_address as string) || (t.pickup_location as string) || '',
      pickupLocationType: ((t.pickup_location_type as string) || 'company') as Trip['pickupLocationType'],
      destinationCompany:
        (t.destination_location_name as string) ||
        compMap.get(t.destination_company_id as string) ||
        'Destination Location',
      destinationLocation: (t.destination_address as string) || (t.destination_location as string) || '',
      destinationLocationType: ((t.destination_location_type as string) || 'company') as Trip['destinationLocationType'],
      goods,
      distanceKm: Number(t.distance_km ?? 0),
      baseCharge: Number(t.base_charge ?? 0),
      additionalCharge: Number(t.additional_charge ?? 0),
      totalRevenue: Number(t.total_revenue ?? 0),
      paidAmount: paidMap.get(id) ?? 0,
      status: t.status as TripStatus,
      syncStatus: 'synced',
      notes: (t.notes as string) ?? '',
    };
  });
}

export async function fetchLiveCompanies(): Promise<Company[]> {
  if (!supabase) return [];
  const { data, error } = await supabase
    .from('company_balances')
    .select('company_id, name, location, total_completed_trips, total_revenue, total_paid, pending_balance')
    .order('name');
  if (error) throw error;

  const { data: details } = await supabase
    .from('companies')
    .select('id, contact_person, phone')
    .is('deleted_at', null);

  const detailMap = new Map<string, { contact: string; phone: string }>();
  for (const d of details ?? []) {
    detailMap.set(d.id as string, {
      contact: (d.contact_person as string) ?? '',
      phone: (d.phone as string) ?? '',
    });
  }

  return (data ?? []).map((row) => {
    const id = row.company_id as string;
    const d = detailMap.get(id);
    return {
      id,
      name: row.name as string,
      contactPerson: d?.contact || '—',
      phone: d?.phone || '—',
      location: (row.location as string) ?? '—',
      totalTrips: Number(row.total_completed_trips ?? 0),
      totalRevenue: Number(row.total_revenue ?? 0),
      totalPaid: Number(row.total_paid ?? 0),
      pendingBalance: Number(row.pending_balance ?? 0),
    };
  });
}

export async function fetchLivePayments(): Promise<PaymentRecord[]> {
  if (!supabase) return [];
  const [payRes, tripsRes, compRes] = await Promise.all([
    supabase
      .from('payments')
      .select('id, trip_id, company_id, payment_date, amount, payment_method, reference_no')
      .is('deleted_at', null)
      .order('payment_date', { ascending: false })
      .limit(200),
    supabase.from('trips').select('id, trip_code').is('deleted_at', null),
    supabase.from('companies').select('id, name').is('deleted_at', null),
  ]);
  if (payRes.error) throw payRes.error;

  const tripMap = new Map<string, string>();
  for (const t of tripsRes.data ?? []) tripMap.set(t.id as string, t.trip_code as string);

  const compMap = new Map<string, string>();
  for (const c of compRes.data ?? []) compMap.set(c.id as string, c.name as string);

  return (payRes.data ?? []).map((p) => ({
    id: p.id as string,
    tripCode: tripMap.get(p.trip_id as string) ?? '—',
    companyName: compMap.get(p.company_id as string) ?? '—',
    paymentDate: p.payment_date as string,
    amount: Number(p.amount ?? 0),
    method: p.payment_method as PaymentMethod,
    referenceNo: (p.reference_no as string) ?? undefined,
  }));
}

export async function fetchLiveFuelRecords(): Promise<FuelRecord[]> {
  if (!supabase) return [];
  const { data, error } = await supabase
    .from('fuel_records')
    .select('id, purchase_date, fuel_station, litres, price_per_litre, total_amount, odometer_reading, payment_method')
    .is('deleted_at', null)
    .order('purchase_date', { ascending: false })
    .limit(200);
  if (error) throw error;

  return (data ?? []).map((f) => ({
    id: f.id as string,
    purchaseDate: f.purchase_date as string,
    station: f.fuel_station as string,
    litres: Number(f.litres ?? 0),
    pricePerLitre: Number(f.price_per_litre ?? 0),
    totalAmount: Number(f.total_amount ?? 0),
    odometerReading: Number(f.odometer_reading ?? 0),
    paymentMethod: f.payment_method as PaymentMethod,
  }));
}

export async function fetchLiveExpenses(): Promise<ExpenseRecord[]> {
  if (!supabase) return [];
  const { data, error } = await supabase
    .from('expenses')
    .select('id, expense_date, category, description, vendor, amount, payment_method')
    .is('deleted_at', null)
    .order('expense_date', { ascending: false })
    .limit(200);
  if (error) throw error;

  return (data ?? []).map((e) => ({
    id: e.id as string,
    expenseDate: e.expense_date as string,
    category: e.category as string,
    description: e.description as string,
    vendor: (e.vendor as string) ?? '—',
    amount: Number(e.amount ?? 0),
    paymentMethod: e.payment_method as PaymentMethod,
  }));
}
