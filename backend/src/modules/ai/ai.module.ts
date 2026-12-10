import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { CategoriesModule } from '../categories/categories.module';
import { InventoryModule } from '../inventory/inventory.module';
import { PriceRulesModule } from '../price-rules/price-rules.module';
import { ProcurementModule } from '../procurement/procurement.module';
import { ProductsModule } from '../products/products.module';
import { UsersModule } from '../users/users.module';
import { AiChecklistService } from './ai-checklist.service';
import { AiCreditsService } from './ai-credits.service';
import { AiFilesService } from './ai-files.service';
import { AiInsightsService } from './ai-insights.service';
import { AiMappingService } from './ai-mapping.service';
import { AiSessionsService } from './ai-sessions.service';
import { AiController } from './ai.controller';
import { AiRepository } from './ai.repository';
import { ChangeSetApplyService } from './change-set-apply.service';
import { ChangeSetsService } from './change-sets.service';
import { AI_PROVIDER } from './provider/ai-provider';
import { selectAiProvider } from './provider/ai-provider.factory';

/**
 * AI assistant. LimitService (global EntitlementsModule) is injected @Optional. PermissionsModule, BlobStorageModule
 * and ConfigModule are global. ProcurementModule is imported so VendorsService exists (it is resolved with
 * moduleRef strict:false until the planner exports it).
 */
@Module({
  imports: [AuthModule, ProductsModule, CategoriesModule, UsersModule, InventoryModule, PriceRulesModule, ProcurementModule],
  controllers: [AiController],
  providers: [
    { provide: AI_PROVIDER, useFactory: () => selectAiProvider(process.env) },
    AiRepository,
    AiCreditsService,
    AiFilesService,
    AiMappingService,
    ChangeSetsService,
    ChangeSetApplyService,
    AiSessionsService,
    AiChecklistService,
    AiInsightsService,
  ],
  exports: [AiCreditsService],
})
export class AiModule {}
