import { Global, Module } from '@nestjs/common';
import { FranchiseScopeGuard } from '../guards/franchise-scope.guard';
import { OutletScopeService } from './outlet-scope';
import { OutletScopeRepository } from './outlet-scope.repository';

/**
 * Global so any module can inject OutletScopeService (hoScope / resolveOutletIds) and so AppModule can
 * register FranchiseScopeGuard as a global guard.
 */
@Global()
@Module({
  providers: [OutletScopeRepository, OutletScopeService, FranchiseScopeGuard],
  exports: [OutletScopeRepository, OutletScopeService, FranchiseScopeGuard],
})
export class OutletScopeModule {}
