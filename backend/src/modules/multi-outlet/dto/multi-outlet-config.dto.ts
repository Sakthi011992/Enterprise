import { Type } from 'class-transformer';
import { IsBoolean, IsNumber, IsOptional, IsString, Matches, Max, Min } from 'class-validator';

/** PUT /multi-outlet/config. Every field is optional; what is left out keeps its current value. */
export class UpdateMultiOutletConfigDto {
  /** GST state code of the franchisor, "33". Decides CGST+SGST vs IGST on royalty and supplies. */
  @IsOptional() @IsString() @Matches(/^[0-9]{2}$/, { message: 'franchisorStateCode: 2 digits, e.g. 33' })
  franchisorStateCode?: string;

  @IsOptional() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) @Max(100)
  royaltyGstPercent?: number;

  @IsOptional() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) @Max(100)
  defaultSupplyGstPercent?: number;

  @IsOptional() @IsBoolean()
  allowLiquorInterOutlet?: boolean;
}
