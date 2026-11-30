import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsInt,
  IsNumber,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';

export class LoyaltyTierDto {
  @IsString() @Matches(/^[A-Z][A-Z0-9_]{0,23}$/) key!: string;
  @IsString() @MinLength(1) @MaxLength(30) name!: string;
  @IsNumber() @Min(0) @Max(100_000_000) minLifetimeSpend!: number;
  @IsNumber() @Min(1) @Max(10) multiplier!: number;
}

export class LoyaltyConfigDto {
  @IsBoolean() enabled!: boolean;
  @IsNumber() @Min(0) @Max(100) earnPointsPer100!: number;
  @IsBoolean() earnOnLiquor!: boolean;
  @IsNumber() @Min(0.01) @Max(10) pointValue!: number;
  @IsInt() @Min(0) @Max(100000) minRedeemPoints!: number;
  @IsNumber() @Min(1) @Max(100) maxRedeemPercent!: number;

  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(8)
  @ValidateNested({ each: true })
  @Type(() => LoyaltyTierDto)
  tiers!: LoyaltyTierDto[];
}

export class SegmentsConfigDto {
  @IsInt() @Min(1) @Max(3650) lapsedDays!: number;
}

/** PUT /crm/config. The full object is required (every field of CrmConfigValue). */
export class UpdateCrmConfigDto {
  @ValidateNested()
  @Type(() => LoyaltyConfigDto)
  loyalty!: LoyaltyConfigDto;

  @ValidateNested()
  @Type(() => SegmentsConfigDto)
  segments!: SegmentsConfigDto;
}
