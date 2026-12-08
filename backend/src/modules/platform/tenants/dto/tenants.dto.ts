import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsEmail,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';

export class TenantListQueryDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  plan?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  status?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  q?: string;
}

export class NewTenantAdminDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  name: string;

  @ApiProperty()
  @IsString()
  @Matches(/^[A-Za-z0-9._@-]{3,60}$/, { message: 'username must be 3-60 letters, digits or . _ @ -' })
  username: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsEmail()
  email?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(30)
  phone?: string;
}

export class NewTenantOutletDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  name: string;

  @ApiProperty()
  @IsString()
  @Matches(/^[A-Za-z0-9_-]{1,20}$/)
  code: string;

  @ApiProperty({ example: 'Asia/Kolkata' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(60)
  timezone: string;
}

export class CreateTenantDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  name: string;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(80)
  city: string;

  @ApiProperty({ example: '27', description: 'GST state code' })
  @IsString()
  @Matches(/^[0-9]{2}$/)
  stateCode: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @Matches(/^[0-9]{2}[A-Z0-9]{13}$/)
  gstin?: string;

  @ApiProperty({ example: 'growth' })
  @IsString()
  @IsNotEmpty()
  planKey: string;

  @ApiProperty({ enum: ['MONTHLY', 'YEARLY'] })
  @IsIn(['MONTHLY', 'YEARLY'])
  cycle: 'MONTHLY' | 'YEARLY';

  @ApiProperty({ description: '0 = paid from today' })
  @IsInt()
  @Min(0)
  @Max(90)
  trialDays: number;

  @ApiProperty({ type: NewTenantAdminDto })
  @ValidateNested()
  @Type(() => NewTenantAdminDto)
  admin: NewTenantAdminDto;

  @ApiProperty({ type: NewTenantOutletDto })
  @ValidateNested()
  @Type(() => NewTenantOutletDto)
  outlet: NewTenantOutletDto;
}

export class SubscriptionAddonDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  key: string;

  @ApiProperty({ description: '0 removes the add-on' })
  @IsInt()
  @Min(0)
  @Max(100)
  quantity: number;
}

export class UpdateSubscriptionDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  planKey?: string;

  @ApiPropertyOptional({ enum: ['MONTHLY', 'YEARLY'] })
  @IsOptional()
  @IsIn(['MONTHLY', 'YEARLY'])
  cycle?: 'MONTHLY' | 'YEARLY';

  @ApiPropertyOptional({ nullable: true, description: 'Price per cycle replacing the plan price; null clears it' })
  @IsOptional()
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  customPrice?: number | null;

  @ApiPropertyOptional({ type: [SubscriptionAddonDto], description: 'The full set of add-ons after the change' })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(20)
  @ValidateNested({ each: true })
  @Type(() => SubscriptionAddonDto)
  addons?: SubscriptionAddonDto[];

  @ApiProperty({ enum: ['NOW', 'RENEWAL'] })
  @IsIn(['NOW', 'RENEWAL'])
  effective: 'NOW' | 'RENEWAL';

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(40)
  couponCode?: string;
}

export class FeatureOverrideDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  featureKey: string;

  @ApiProperty()
  @IsBoolean()
  enabled: boolean;

  @ApiPropertyOptional({ description: 'Pilot until this date (ISO)' })
  @IsOptional()
  @IsString()
  until?: string;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(300)
  reason: string;
}

export class LimitOverrideDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  key: string;

  @ApiProperty({ nullable: true, description: 'null = unlimited' })
  @IsOptional()
  @IsInt()
  @Min(0)
  value: number | null;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(300)
  reason: string;
}

export class PutOverridesDto {
  @ApiProperty({ type: [FeatureOverrideDto] })
  @IsArray()
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => FeatureOverrideDto)
  features: FeatureOverrideDto[];

  @ApiProperty({ type: [LimitOverrideDto] })
  @IsArray()
  @ArrayMaxSize(20)
  @ValidateNested({ each: true })
  @Type(() => LimitOverrideDto)
  limits: LimitOverrideDto[];
}

export class TenantFlagItemDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  flagKey: string;

  @ApiProperty({ nullable: true, description: 'null removes the tenant setting' })
  @IsOptional()
  @IsBoolean()
  enabled: boolean | null;
}

export class PutTenantFlagsDto {
  @ApiProperty({ type: [TenantFlagItemDto] })
  @IsArray()
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => TenantFlagItemDto)
  flags: TenantFlagItemDto[];

  @ApiPropertyOptional({ description: 'Add or remove the tenant from the beta group' })
  @IsOptional()
  @IsBoolean()
  beta?: boolean;
}

export class ReasonDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(300)
  reason: string;
}

export class DecidePlanRequestDto {
  @ApiProperty()
  @IsBoolean()
  approve: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;
}

export class PlanRequestQueryDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  status?: string;
}
