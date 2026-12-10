import { Type } from 'class-transformer';
import { ArrayMaxSize, ArrayMinSize, IsArray, IsBoolean, IsIn, IsInt, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';

export const SESSION_SCOPES = ['LOGS', 'ACTIONS', 'VIEW_AS'] as const;
export const SESSION_ACTIONS = ['REFRESH_CONFIG', 'CLEAR_PRINT_QUEUE', 'RESTART_APP', 'VERBOSE_LOGS', 'ROLLBACK_FLAG'] as const;
export const TICKET_STATUSES = ['OPEN', 'IN_PROGRESS', 'WAITING_CUSTOMER', 'RESOLVED', 'CLOSED'] as const;
export const TICKET_PRIORITIES = ['P1', 'P2', 'P3'] as const;

export class CreateTicketDto {
  @IsString() @MinLength(3) @MaxLength(200) subject!: string;
  @IsOptional() @IsString() @MaxLength(4000) description?: string;
  @IsOptional() @IsString() outletId?: string;
  @IsOptional() @IsString() deviceId?: string;
}

export class NoteDto {
  @IsString() @MinLength(1) @MaxLength(4000) body!: string;
}

export class DecideSessionDto {
  @IsBoolean() approve!: boolean;
  @IsOptional() @Type(() => Number) @IsInt() @IsIn([15, 30, 60]) minutes?: number;
}

export class SessionListQueryDto {
  @IsOptional() @IsString() status?: string;
}

export class RequestSessionDto {
  @IsString() tenantId!: string;
  @IsOptional() @IsString() ticketId?: string;
  @IsOptional() @IsString() deviceId?: string;
  @IsString() @MinLength(3) @MaxLength(500) reason!: string;
  @IsArray() @ArrayMinSize(1) @ArrayMaxSize(3) @IsIn(SESSION_SCOPES as unknown as string[], { each: true }) scope!: string[];
  @IsOptional() @Type(() => Number) @IsInt() @IsIn([15, 30, 60]) minutes?: number;
}

export class SessionActionDto {
  @IsIn(SESSION_ACTIONS as unknown as string[]) action!: (typeof SESSION_ACTIONS)[number];
  @IsOptional() @IsString() @MaxLength(200) target?: string;
}

export class TicketQueryDto {
  @IsOptional() @IsString() tenantId?: string;
  @IsOptional() @IsIn(TICKET_STATUSES as unknown as string[]) status?: string;
  @IsOptional() @IsIn(TICKET_PRIORITIES as unknown as string[]) priority?: string;
}

export class AssignDto {
  @IsOptional() @IsString() assignedToId?: string | null;
}

export class PriorityDto {
  @IsIn(TICKET_PRIORITIES as unknown as string[]) priority!: 'P1' | 'P2' | 'P3';
}

export class StatusDto {
  @IsIn(TICKET_STATUSES as unknown as string[]) status!: (typeof TICKET_STATUSES)[number];
}

export class CloseTicketDto {
  @IsString() @MinLength(1) @MaxLength(4000) resolution!: string;
  @IsString() @MinLength(1) @MaxLength(4000) customerMessage!: string;
}

export class LogsQueryDto {
  @IsOptional() @IsString() after?: string;
  @IsOptional() @IsIn(['DEBUG', 'INFO', 'WARN', 'ERROR']) severity?: 'DEBUG' | 'INFO' | 'WARN' | 'ERROR';
  @IsOptional() @IsString() deviceId?: string;
}
