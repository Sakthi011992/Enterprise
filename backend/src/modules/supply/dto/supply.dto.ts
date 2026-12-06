import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsDefined,
  IsIn,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { DecimalInput } from '../../inventory/decimal-input';

export const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;
export const INDENT_STATUSES = ['DRAFT', 'SUBMITTED', 'ACCEPTED', 'DISPATCHED', 'RECEIVED', 'REJECTED', 'CANCELLED'] as const;
export const SHORT_REASONS = ['DAMAGED', 'SHORT_SHIPPED', 'EXPIRED', 'OTHER'] as const;
export type ShortReason = (typeof SHORT_REASONS)[number];

// ---------------------------------------------------------------------------
// Indents
// ---------------------------------------------------------------------------

export class IndentListQueryDto {
  @IsOptional()
  @IsIn(['out', 'in'])
  direction?: 'out' | 'in';

  @IsOptional()
  @IsIn(INDENT_STATUSES)
  status?: (typeof INDENT_STATUSES)[number];

  @IsOptional()
  @Matches(DATE_PATTERN)
  from?: string;

  @IsOptional()
  @Matches(DATE_PATTERN)
  to?: string;
}

export class SuggestQueryDto {
  @IsString()
  toLocationId: string;

  @IsString()
  fromOutletId: string;
}

export class BoardQueryDto {
  @IsOptional()
  @Matches(DATE_PATTERN)
  date?: string;
}

export class IndentLineInputDto {
  @IsString()
  stockItemId: string;

  @IsDefined()
  qty: DecimalInput;

  @IsOptional()
  @IsString()
  @MaxLength(200)
  note?: string;
}

export class CreateIndentDto {
  @IsString()
  fromOutletId: string;

  @IsString()
  toLocationId: string;

  @Matches(DATE_PATTERN)
  neededBy: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;

  @IsArray()
  @ArrayMaxSize(200)
  @ValidateNested({ each: true })
  @Type(() => IndentLineInputDto)
  lines: IndentLineInputDto[];
}

/** PUT replaces the header fields and the lines of a DRAFT. */
export class UpdateIndentDto extends CreateIndentDto {}

export class AcceptLineDto {
  @IsString()
  lineId: string;

  @IsDefined()
  qtyApproved: DecimalInput;
}

export class AcceptIndentDto {
  @IsArray()
  @ArrayMaxSize(200)
  @ValidateNested({ each: true })
  @Type(() => AcceptLineDto)
  lines: AcceptLineDto[];
}

export class RejectIndentDto {
  @IsString()
  @MinLength(1)
  @MaxLength(300)
  reason: string;
}

export class DispatchLineDto {
  @IsString()
  lineId: string;

  @IsDefined()
  qty: DecimalInput;
}

export class DispatchIndentDto {
  @IsString()
  fromLocationId: string;

  @IsArray()
  @ArrayMaxSize(200)
  @ValidateNested({ each: true })
  @Type(() => DispatchLineDto)
  lines: DispatchLineDto[];

  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;
}

export class ReceiveLineDto {
  @IsString()
  lineId: string;

  @IsDefined()
  qtyReceived: DecimalInput;

  @IsOptional()
  @IsIn(SHORT_REASONS)
  shortReason?: ShortReason;

  @IsOptional()
  @IsString()
  @MaxLength(200)
  note?: string;
}

export class ReceiveIndentDto {
  @IsArray()
  @ArrayMaxSize(200)
  @ValidateNested({ each: true })
  @Type(() => ReceiveLineDto)
  lines: ReceiveLineDto[];
}

// ---------------------------------------------------------------------------
// Production
// ---------------------------------------------------------------------------

export class RecipeLineDto {
  @IsString()
  stockItemId: string;

  @IsDefined()
  qty: DecimalInput;
}

export class RecipeDto {
  @IsString()
  outputStockItemId: string;

  @IsDefined()
  outputQty: DecimalInput;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;

  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(60)
  @ValidateNested({ each: true })
  @Type(() => RecipeLineDto)
  lines: RecipeLineDto[];

  @IsOptional()
  @IsBoolean()
  active?: boolean;
}

export class BatchInputDto {
  @IsString()
  stockItemId: string;

  @IsDefined()
  qty: DecimalInput;
}

export class ProductionBatchDto {
  @IsString()
  recipeId: string;

  @IsString()
  locationId: string;

  @IsDefined()
  multiplier: DecimalInput;

  @IsOptional()
  @IsArray()
  @ArrayMaxSize(60)
  @ValidateNested({ each: true })
  @Type(() => BatchInputDto)
  inputs?: BatchInputDto[];

  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;
}

export class ProductionListQueryDto {
  @IsOptional()
  @Matches(DATE_PATTERN)
  from?: string;

  @IsOptional()
  @Matches(DATE_PATTERN)
  to?: string;
}
