/** GET/PUT /multi-outlet/config. Percentages are strings with 2 dp, like money. */
export interface MultiOutletConfigValue {
  franchisorStateCode: string;
  royaltyGstPercent: string;
  defaultSupplyGstPercent: string;
  allowLiquorInterOutlet: boolean;
}

/** Defaults used while a tenant has no row (and written on the first PUT). */
export const MULTI_OUTLET_DEFAULTS: MultiOutletConfigValue = {
  franchisorStateCode: '33',
  royaltyGstPercent: '18.00',
  defaultSupplyGstPercent: '5.00',
  allowLiquorInterOutlet: false,
};
