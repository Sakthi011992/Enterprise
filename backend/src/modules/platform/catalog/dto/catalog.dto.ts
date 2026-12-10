import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsObject,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';

export class PlanFeatureDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  key: string;

  @ApiProperty({ enum: ['INCLUDED', 'ADDON'] })
  @IsIn(['INCLUDED', 'ADDON'])
  mode: 'INCLUDED' | 'ADDON';
}

export class PlanLimitDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  key: string;

  @ApiProperty({ nullable: true, description: 'null = unlimited' })
  @IsOptional()
  @IsInt()
  @Min(0)
  value: number | null;
}

export class PutPlanDraftDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(80)
  name: string;

  @ApiProperty({ nullable: true, description: 'null = custom price' })
  @IsOptional()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  priceMonthly: number | null;

  @ApiProperty({ nullable: true })
  @IsOptional()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  priceYearly: number | null;

  @ApiProperty({ type: [PlanFeatureDto] })
  @IsArray()
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => PlanFeatureDto)
  features: PlanFeatureDto[];

  @ApiProperty({ type: [PlanLimitDto] })
  @IsArray()
  @ArrayMaxSize(20)
  @ValidateNested({ each: true })
  @Type(() => PlanLimitDto)
  limits: PlanLimitDto[];

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(1000)
  notes?: string;
}

export class PutAddonDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(80)
  name: string;

  @ApiProperty({ type: [String] })
  @IsArray()
  @ArrayMaxSize(30)
  @IsString({ each: true })
  featureKeys: string[];

  @ApiPropertyOptional({ nullable: true, example: { screens: 5 } })
  @IsOptional()
  @IsObject()
  limitDeltas?: Record<string, number> | null;

  @ApiProperty()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  priceMonthly: number;

  @ApiProperty()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  priceYearly: number;

  @ApiProperty()
  @IsBoolean()
  stackable: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class CreateCouponDto {
  @ApiProperty()
  @IsString()
  @Matches(/^[A-Za-z0-9_-]{3,40}$/)
  code: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.01)
  @Max(100)
  percentOff?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.01)
  amountOff?: number;

  @ApiProperty({ description: 'Billing cycles the coupon applies to' })
  @IsInt()
  @Min(1)
  @Max(60)
  cycles: number;

  @ApiPropertyOptional({ description: 'ISO date after which it cannot be applied' })
  @IsOptional()
  @IsString()
  validUntil?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}
