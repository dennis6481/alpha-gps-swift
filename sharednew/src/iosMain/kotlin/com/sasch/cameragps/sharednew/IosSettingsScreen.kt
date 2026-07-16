package com.sasch.cameragps.sharednew

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import cameragps.sharednew.generated.resources.Res
import cameragps.sharednew.generated.resources.app_controls
import cameragps.sharednew.generated.resources.arrow_back_24px
import cameragps.sharednew.generated.resources.auto_scan
import cameragps.sharednew.generated.resources.auto_scan_description
import cameragps.sharednew.generated.resources.back
import cameragps.sharednew.generated.resources.cancel_button
import cameragps.sharednew.generated.resources.enable_app
import cameragps.sharednew.generated.resources.enable_app_description
import cameragps.sharednew.generated.resources.log_level
import cameragps.sharednew.generated.resources.log_settings
import cameragps.sharednew.generated.resources.settings
import com.diamondedge.logging.LogLevel
import com.sasch.cameragps.sharednew.ui.settings.SharedSettingsCard
import com.sasch.cameragps.sharednew.ui.settings.SharedSettingsScreen
import com.sasch.cameragps.sharednew.ui.settings.SharedToggleRow
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource
import platform.Foundation.NSLog

@Composable
internal fun IosSettingsScreen(
    isAppEnabled: Boolean,
    autoScanEnabled: Boolean,
    onBackClick: () -> Unit,
    onAppEnabledChange: (Boolean) -> Unit,
    onAutoScanEnabledChange: (Boolean) -> Unit,
    onChangeLogLevel: (LogLevel) -> Unit,
) {
    var selectedLogLevel by remember { mutableStateOf(LogLevel.valueOf(IosAppPreferences.getLogLevel())) }

    SharedSettingsScreen(
        title = stringResource(Res.string.settings),
        onBackClick = onBackClick,
        onTitleClick = {},
        navigationIcon = {
            Icon(
                painterResource(Res.drawable.arrow_back_24px),
                contentDescription = stringResource(Res.string.back)
            )
        },
    ) { paddingValues ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(paddingValues)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
            contentPadding = PaddingValues(bottom = 16.dp),
        ) {
            item {
                SharedSettingsCard(title = stringResource(Res.string.app_controls)) {
                    SharedToggleRow(
                        title = stringResource(Res.string.enable_app),
                        description = stringResource(Res.string.enable_app_description),
                        checked = isAppEnabled,
                        onCheckedChange = onAppEnabledChange,
                    )
                    SharedToggleRow(
                        title = stringResource(Res.string.auto_scan),
                        description = stringResource(Res.string.auto_scan_description),
                        checked = autoScanEnabled,
                        onCheckedChange = onAutoScanEnabledChange,
                    )
                }
            }

            item {
                IosLogLevelPlaceholderCard(
                    selectedLevel = selectedLogLevel,
                    onLevelSelected = {
                        selectedLogLevel = it
                        IosAppPreferences.setLogLevel(it.name)
                        NSLog("selected log level: ${it.name}")
                        onChangeLogLevel(it)
                    },
                )
            }
        }
    }
}

@Composable
private fun IosLogLevelPlaceholderCard(
    selectedLevel: LogLevel,
    onLevelSelected: (LogLevel) -> Unit,
) {
    var showLogLevelDialog by remember { mutableStateOf(false) }

    SharedSettingsCard(title = stringResource(Res.string.log_settings)) {

        Surface(
            modifier = Modifier
                .fillMaxWidth()
                .clickable { showLogLevelDialog = true },
            shape = RoundedCornerShape(8.dp),
            color = MaterialTheme.colorScheme.surfaceVariant,
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = stringResource(Res.string.log_level),
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.Medium,
                )
                Text(
                    text = selectedLevel.name,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }

        if (showLogLevelDialog) {
            AlertDialog(
                onDismissRequest = { showLogLevelDialog = false },
                title = {
                    Text(
                        text = stringResource(Res.string.log_level),
                        style = MaterialTheme.typography.headlineSmall,
                    )
                },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        LogLevel.entries.forEach { level ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        onLevelSelected(level)
                                        showLogLevelDialog = false
                                    }
                                    .padding(vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                RadioButton(
                                    selected = level == selectedLevel,
                                    onClick = {
                                        onLevelSelected(level)
                                        showLogLevelDialog = false
                                    },
                                )
                                Text(
                                    text = level.name,
                                    modifier = Modifier.padding(start = 8.dp),
                                    style = MaterialTheme.typography.bodyLarge,
                                )
                            }
                        }
                    }
                },
                confirmButton = {
                    TextButton(onClick = { showLogLevelDialog = false }) {
                        Text(stringResource(Res.string.cancel_button))
                    }
                },
            )
        }
    }
}
