import { ApiProperty, ApiPropertyOptional, OmitType, PartialType } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsIn,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { CLONE_PARTS, CloneSetupPart } from '../clone-setup';

export const OUTLET_KINDS = ['OUTLET', 'CENTRAL_KITCHEN'] as const;
export const OUTLET_OWNERSHIPS = ['COMPANY_OWNED', 'FRANCHISE'] as const;

const upper = ({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim().toUpperCase() : value);

/** Franchise agreement fields (PUT /outlets/:id/franchise, and `franchise` on create / update). */
export class FranchiseTermsDto {
  @ApiProperty({ example: 'Green Valley Hospitality LLP' })
  @IsString()
  @MinLength(2)
  @MaxLength(120)
  franchiseeName: string;

  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(120)
  contactName?: string | null;

  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(30)
  phone?: string | null;

  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(120)
  email?: string | null;

  @ApiProperty({ example: '2026-11-01' })
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'startDate must be YYYY-MM-DD' })
  startDate: string;

  @ApiProperty({ example: 6 })
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(100)
  royaltyPercent: number;

  @ApiPropertyOptional({ example: 2, default: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(100)
  marketingFeePercent?: number;

  @ApiPropertyOptional({ example: 10, default: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(1000)
  supplyMarkupPercent?: number;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  active?: boolean;
}

export class CloneFromDto {
  @ApiProperty({ description: 'The outlet to copy the setup from' })
  @IsString()
  outletId: string;

  @ApiProperty({ enum: CLONE_PARTS, isArray: true })
  @IsArray()
  @ArrayUnique()
  @IsIn(CLONE_PARTS as unknown as string[], { each: true })
  parts: CloneSetupPart[];
}

export class CreateOutletDto {
  @ApiProperty({ example: 'Main outlet' })
  @IsString()
  @MinLength(2)
  @MaxLength(80)
  name: string;

  @ApiProperty({ example: 'MAIN', description: 'Letters, digits, dash or underscore. Stored in upper case' })
  @Transform(upper)
  @IsString()
  @Matches(/^[A-Z0-9_-]{2,12}$/, { message: 'code must be 2-12 letters, digits, - or _' })
  code: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(200)
  address?: string;

  @ApiPropertyOptional({ example: 'Asia/Kolkata' })
  @IsOptional()
  @IsString()
  @MaxLength(60)
  timezone?: string;

  @ApiPropertyOptional({ enum: OUTLET_KINDS, default: 'OUTLET' })
  @IsOptional()
  @IsIn(OUTLET_KINDS as unknown as string[])
  kind?: (typeof OUTLET_KINDS)[number];

  @ApiPropertyOptional({ enum: OUTLET_OWNERSHIPS, default: 'COMPANY_OWNED' })
  @IsOptional()
  @IsIn(OUTLET_OWNERSHIPS as unknown as string[])
  ownership?: (typeof OUTLET_OWNERSHIPS)[number];

  @ApiPropertyOptional({ nullable: true, description: 'Printed on invoices; null = the business name' })
  @IsOptional()
  @IsString()
  @MaxLength(120)
  legalName?: string | null;

  @ApiPropertyOptional({ nullable: true, example: '33AAAAA0000A1Z5', description: '15 characters, ^[0-9]{2}[A-Z0-9]{13}$' })
  @IsOptional()
  @Transform(upper)
  @IsString()
  @MaxLength(20)
  gstin?: string | null;

  @ApiPropertyOptional({ nullable: true, example: '33', description: 'GST state code; defaults to the first 2 digits of the GSTIN' })
  @IsOptional()
  @IsString()
  @MaxLength(2)
  stateCode?: string | null;

  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @IsString()
  @MaxLength(30)
  phone?: string | null;

  @ApiProperty({ example: 'RTB', description: '1-8 upper case letters or digits, unique per business' })
  @Transform(upper)
  @IsString()
  @Matches(/^[A-Z0-9]{1,8}$/, { message: 'invoicePrefix: 1-8 upper case letters or digits' })
  invoicePrefix: string;

  @ApiPropertyOptional({ type: FranchiseTermsDto, description: 'Required when ownership is FRANCHISE' })
  @IsOptional()
  @ValidateNested()
  @Type(() => FranchiseTermsDto)
  franchise?: FranchiseTermsDto;

  @ApiPropertyOptional({ type: CloneFromDto })
  @IsOptional()
  @ValidateNested()
  @Type(() => CloneFromDto)
  cloneFrom?: CloneFromDto;
}

export class UpdateOutletDto extends PartialType(OmitType(CreateOutletDto, ['cloneFrom'] as const)) {
  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}
